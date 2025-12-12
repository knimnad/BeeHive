"""
MS-LSAM: Multi-Scale Linear Spatial Attention Module
For YOLOv11-Seg Bee Detection (Queen bee, worker bee, drone)

This module implements efficient linear spatial attention with O(n) complexity
instead of standard O(n²) self-attention, making it suitable for high-resolution
segmentation tasks.
"""

import torch
import torch.nn as nn
import torch.nn.functional as F
import math


class LinearSpatialAttention(nn.Module):
    """
    Linear Spatial Attention Block
    
    Uses decomposed attention mechanism:
    - Horizontal (row-wise) attention
    - Vertical (column-wise) attention
    
    Complexity: O(H*W) instead of O(H²*W²)
    """
    
    def __init__(self, in_channels, reduction_ratio=4):
        super().__init__()
        self.in_channels = in_channels
        mid_channels = max(in_channels // reduction_ratio, 8)
        
        # Horizontal attention (along width)
        self.h_pool = nn.AdaptiveAvgPool2d((None, 1))  # H x 1
        self.h_conv = nn.Sequential(
            nn.Conv2d(in_channels, mid_channels, 1),
            nn.BatchNorm2d(mid_channels),
            nn.SiLU(inplace=True),
            nn.Conv2d(mid_channels, in_channels, 1),
            nn.Sigmoid()
        )
        
        # Vertical attention (along height)
        self.v_pool = nn.AdaptiveAvgPool2d((1, None))  # 1 x W
        self.v_conv = nn.Sequential(
            nn.Conv2d(in_channels, mid_channels, 1),
            nn.BatchNorm2d(mid_channels),
            nn.SiLU(inplace=True),
            nn.Conv2d(mid_channels, in_channels, 1),
            nn.Sigmoid()
        )
        
        # Spatial conv for local context
        self.spatial_conv = nn.Sequential(
            nn.Conv2d(in_channels, in_channels, 3, padding=1, groups=in_channels),
            nn.BatchNorm2d(in_channels),
            nn.SiLU(inplace=True)
        )
        
    def forward(self, x):
        B, C, H, W = x.shape
        
        # Horizontal attention
        h_attn = self.h_pool(x)  # B, C, H, 1
        h_attn = self.h_conv(h_attn)  # B, C, H, 1
        
        # Vertical attention
        v_attn = self.v_pool(x)  # B, C, 1, W
        v_attn = self.v_conv(v_attn)  # B, C, 1, W
        
        # Combine: element-wise product creates 2D attention map
        spatial_attn = h_attn * v_attn  # B, C, H, W (broadcasting)
        
        # Apply spatial attention with local context
        out = x * spatial_attn + self.spatial_conv(x)
        
        return out


class MultiScaleBranch(nn.Module):
    """
    Single scale branch of MS-LSAM
    Processes features at a specific scale with linear attention
    """
    
    def __init__(self, in_channels, out_channels, scale_factor=1):
        super().__init__()
        self.scale_factor = scale_factor
        
        # Pre-processing conv
        self.pre_conv = nn.Sequential(
            nn.Conv2d(in_channels, out_channels, 1),
            nn.BatchNorm2d(out_channels),
            nn.SiLU(inplace=True)
        )
        
        # Linear Spatial Attention
        self.lsa = LinearSpatialAttention(out_channels)
        
        # Post-processing conv
        self.post_conv = nn.Sequential(
            nn.Conv2d(out_channels, out_channels, 3, padding=1),
            nn.BatchNorm2d(out_channels),
            nn.SiLU(inplace=True)
        )
        
    def forward(self, x):
        B, C, H, W = x.shape
        
        # Downsample if needed
        if self.scale_factor > 1:
            x_scaled = F.avg_pool2d(x, kernel_size=self.scale_factor, stride=self.scale_factor)
        else:
            x_scaled = x
        
        # Process
        out = self.pre_conv(x_scaled)
        out = self.lsa(out)
        out = self.post_conv(out)
        
        # Upsample back to original resolution
        if self.scale_factor > 1:
            out = F.interpolate(out, size=(H, W), mode='bilinear', align_corners=False)
        
        return out


class MS_LSAM(nn.Module):
    """
    Multi-Scale Linear Spatial Attention Module
    
    Designed for bee detection with varying sizes:
    - Scale 1 (1x): Fine details for small worker bees
    - Scale 2 (2x): Medium details for drones
    - Scale 3 (4x): Coarse details for Queen bees (larger)
    
    Args:
        c1 (int): Input channels
        c2 (int): Output channels (default same as c1)
        scales (list): Downsampling factors for each scale branch
    """
    
    def __init__(self, c1, c2=None, scales=[1, 2, 4]):
        super().__init__()
        c2 = c2 or c1
        if not scales:
            raise ValueError("MS_LSAM: scales must be a non-empty list")

        self.num_scales = len(scales)

        # Split c2 across branches so concatenation always totals exactly c2.
        # Example: c2=256, num_scales=3 -> [85, 85, 86] (sum=256)
        base = c2 // self.num_scales
        if base <= 0:
            raise ValueError(f"MS_LSAM: c2={c2} too small for num_scales={self.num_scales}")
        remainder = c2 - base * self.num_scales
        branch_channels = [base] * self.num_scales
        branch_channels[-1] += remainder
        
        # Multi-scale branches
        self.branches = nn.ModuleList(
            [MultiScaleBranch(c1, ch, scale_factor=s) for ch, s in zip(branch_channels, scales)]
        )
        
        # Channel attention for adaptive fusion
        ca_hidden = max(c2 // 4, 8)
        self.channel_attn = nn.Sequential(
            nn.AdaptiveAvgPool2d(1),
            nn.Conv2d(c2, ca_hidden, 1),
            nn.SiLU(inplace=True),
            nn.Conv2d(ca_hidden, c2, 1),
            nn.Sigmoid()
        )
        
        # Final fusion conv
        self.fusion = nn.Sequential(
            nn.Conv2d(c2, c2, 1),
            nn.BatchNorm2d(c2),
            nn.SiLU(inplace=True)
        )
        
        # Skip connection
        self.skip = nn.Identity() if c1 == c2 else nn.Sequential(
            nn.Conv2d(c1, c2, 1),
            nn.BatchNorm2d(c2)
        )
        
    def forward(self, x):
        # Process through each scale branch
        branch_outputs = [branch(x) for branch in self.branches]
        
        # Concatenate multi-scale features
        multi_scale = torch.cat(branch_outputs, dim=1)
        
        # Channel attention for adaptive weighting
        attn = self.channel_attn(multi_scale)
        multi_scale = multi_scale * attn
        
        # Fusion with skip connection
        out = self.fusion(multi_scale) + self.skip(x)
        
        return out


class C2f_MSLSAM(nn.Module):
    """
    C2f block with MS-LSAM integration
    Drop-in replacement for standard C2f in YOLOv11
    
    This combines the efficient CSP structure with multi-scale attention
    """
    
    def __init__(self, c1, c2, n=1, shortcut=False, g=1, e=0.5):
        super().__init__()
        self.c = int(c2 * e)  # hidden channels
        self.cv1 = nn.Sequential(
            nn.Conv2d(c1, 2 * self.c, 1),
            nn.BatchNorm2d(2 * self.c),
            nn.SiLU(inplace=True)
        )
        self.cv2 = nn.Sequential(
            nn.Conv2d((2 + n) * self.c, c2, 1),
            nn.BatchNorm2d(c2),
            nn.SiLU(inplace=True)
        )
        
        # Bottleneck blocks with MS-LSAM
        self.m = nn.ModuleList([
            nn.Sequential(
                nn.Conv2d(self.c, self.c, 3, padding=1),
                nn.BatchNorm2d(self.c),
                nn.SiLU(inplace=True),
                MS_LSAM(self.c, self.c, scales=[1, 2]),  # MS-LSAM integration
                nn.Conv2d(self.c, self.c, 3, padding=1),
                nn.BatchNorm2d(self.c),
                nn.SiLU(inplace=True)
            ) for _ in range(n)
        ])
        
    def forward(self, x):
        y = list(self.cv1(x).chunk(2, 1))
        y.extend(m(y[-1]) for m in self.m)
        return self.cv2(torch.cat(y, 1))


class SPPF_MSLSAM(nn.Module):
    """
    SPPF with MS-LSAM for enhanced multi-scale feature extraction
    Replaces standard SPPF in the backbone
    """
    
    def __init__(self, c1, c2, k=5):
        super().__init__()
        c_ = c1 // 2
        self.cv1 = nn.Sequential(
            nn.Conv2d(c1, c_, 1),
            nn.BatchNorm2d(c_),
            nn.SiLU(inplace=True)
        )
        self.cv2 = nn.Sequential(
            nn.Conv2d(c_ * 4, c2, 1),
            nn.BatchNorm2d(c2),
            nn.SiLU(inplace=True)
        )
        self.m = nn.MaxPool2d(kernel_size=k, stride=1, padding=k // 2)
        
        # MS-LSAM after SPPF
        self.mslsam = MS_LSAM(c2, c2, scales=[1, 2, 4])
        
    def forward(self, x):
        x = self.cv1(x)
        y1 = self.m(x)
        y2 = self.m(y1)
        y3 = self.m(y2)
        out = self.cv2(torch.cat((x, y1, y2, y3), 1))
        return self.mslsam(out)


# ============================================================
# Ultralytics Registration Hook
# ============================================================

def register_mslsam_modules():
    """
    Register MS-LSAM modules with Ultralytics
    Call this BEFORE loading or creating a YOLO model
    """
    from ultralytics.nn import modules as ultralytics_modules
    
    # Register custom modules
    ultralytics_modules.MS_LSAM = MS_LSAM
    ultralytics_modules.C2f_MSLSAM = C2f_MSLSAM
    ultralytics_modules.SPPF_MSLSAM = SPPF_MSLSAM
    
    # Also add to the modules __all__ if it exists
    if hasattr(ultralytics_modules, '__all__'):
        ultralytics_modules.__all__.extend(['MS_LSAM', 'C2f_MSLSAM', 'SPPF_MSLSAM'])
    
    print("✓ MS-LSAM modules registered with Ultralytics")
    return True


# ============================================================
# Testing
# ============================================================

if __name__ == "__main__":
    # Test MS-LSAM module
    print("Testing MS-LSAM Module...")
    
    # Simulate feature map from backbone
    x = torch.randn(2, 256, 64, 64)  # Batch=2, Channels=256, H=64, W=64
    
    # Test basic MS-LSAM
    mslsam = MS_LSAM(256, 256)
    out = mslsam(x)
    print(f"Input shape:  {x.shape}")
    print(f"Output shape: {out.shape}")
    
    # Test C2f_MSLSAM
    c2f_mslsam = C2f_MSLSAM(256, 256, n=2)
    out2 = c2f_mslsam(x)
    print(f"C2f_MSLSAM output: {out2.shape}")
    
    # Count parameters
    params = sum(p.numel() for p in mslsam.parameters())
    print(f"MS-LSAM parameters: {params:,}")
    
    print("\n✓ All tests passed!")
