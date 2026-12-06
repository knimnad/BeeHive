import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/analysis_history.dart';
import '../services/storage_service.dart';

class DetailViewScreen extends StatefulWidget {
  final AnalysisHistory history;

  const DetailViewScreen({super.key, required this.history});

  @override
  State<DetailViewScreen> createState() => _DetailViewScreenState();
}

class _DetailViewScreenState extends State<DetailViewScreen> {
  static const Color primaryGreen = Color(0xFF66BB6A);
  static const Color lightGreen = Color(0xFF81C784);
  static const Color darkGreen = Color(0xFF2E7D32);

  final StorageService _storageService = StorageService();
  bool _showingOutput = true;
  bool _isSaving = false;

  Future<void> _saveToGallery(String imagePath, String type) async {
    setState(() => _isSaving = true);

    try {
      final success = await _storageService.saveToGallery(imagePath);

      setState(() => _isSaving = false);

      if (success) {
        _showSnackBar('$type image saved to gallery!', isSuccess: true);
      } else {
        _showSnackBar('Failed to save image. Check permissions.',
            isError: true);
      }
    } catch (e) {
      setState(() => _isSaving = false);
      _showSnackBar('Error saving image', isError: true);
    }
  }

  Future<void> _deleteAnalysis() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Analysis'),
        content: const Text('Are you sure you want to delete this analysis?'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _storageService.deleteHistory(widget.history.id);
        if (mounted) {
          Navigator.pop(context, true);
          _showSnackBar('Analysis deleted', isSuccess: true);
        }
      } catch (e) {
        _showSnackBar('Failed to delete', isError: true);
      }
    }
  }

  void _showSnackBar(String message,
      {bool isSuccess = false, bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isSuccess
            ? primaryGreen
            : isError
                ? Colors.red[400]
                : Colors.blue[400],
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _buildAppBar(isTablet),
      body: Column(
        children: [
          _buildImageToggle(isTablet),
          Expanded(child: _buildImageDisplay()),
          _buildActionButtons(isTablet),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(bool isTablet) {
    return AppBar(
      backgroundColor: Colors.black,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.close, color: Colors.white, size: isTablet ? 28 : 24),
        onPressed: () => Navigator.pop(context),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Analysis Details',
            style: TextStyle(
              fontSize: isTablet ? 20 : 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          Text(
            DateFormat('MMM dd, yyyy • hh:mm a')
                .format(widget.history.timestamp),
            style: TextStyle(
              fontSize: isTablet ? 13 : 11,
              color: Colors.grey[400],
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          icon: Icon(Icons.delete,
              color: Colors.red[400], size: isTablet ? 28 : 24),
          onPressed: _deleteAnalysis,
        ),
      ],
    );
  }

  Widget _buildImageToggle(bool isTablet) {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[900],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _showingOutput = false),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: !_showingOutput ? primaryGreen : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.image,
                      color: Colors.white,
                      size: isTablet ? 22 : 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Original',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isTablet ? 16 : 14,
                        fontWeight: !_showingOutput
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _showingOutput = true),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: _showingOutput ? primaryGreen : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      color: Colors.white,
                      size: isTablet ? 22 : 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'AI Result',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isTablet ? 16 : 14,
                        fontWeight: _showingOutput
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageDisplay() {
    final imagePath = _showingOutput
        ? widget.history.outputImagePath
        : widget.history.inputImagePath;

    return InteractiveViewer(
      minScale: 0.5,
      maxScale: 4.0,
      child: Center(
        child: Image.file(
          File(imagePath),
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) {
            return Container(
              color: Colors.grey[900],
              child: const Center(
                child: Icon(Icons.broken_image, size: 64, color: Colors.grey),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildActionButtons(bool isTablet) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[900],
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: _buildActionButton(
                    onPressed: _isSaving
                        ? null
                        : () => _saveToGallery(
                              widget.history.inputImagePath,
                              'Original',
                            ),
                    icon: Icons.download,
                    label: 'Save Original',
                    isTablet: isTablet,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildActionButton(
                    onPressed: _isSaving
                        ? null
                        : () => _saveToGallery(
                              widget.history.outputImagePath,
                              'AI Result',
                            ),
                    icon: Icons.download,
                    label: 'Save Result',
                    isPrimary: true,
                    isTablet: isTablet,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey[850],
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline,
                      color: lightGreen, size: isTablet ? 20 : 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Pinch to zoom • Tap buttons to switch view',
                      style: TextStyle(
                        color: Colors.grey[400],
                        fontSize: isTablet ? 13 : 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required VoidCallback? onPressed,
    required IconData icon,
    required String label,
    required bool isTablet,
    bool isPrimary = false,
  }) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          gradient: isPrimary
              ? const LinearGradient(colors: [primaryGreen, lightGreen])
              : null,
          color: isPrimary ? null : Colors.grey[800],
          borderRadius: BorderRadius.circular(12),
          border: isPrimary ? null : Border.all(color: Colors.grey[700]!),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_isSaving)
              SizedBox(
                width: isTablet ? 20 : 18,
                height: isTablet ? 20 : 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isPrimary ? Colors.white : primaryGreen,
                  ),
                ),
              )
            else
              Icon(
                icon,
                color: isPrimary ? Colors.white : primaryGreen,
                size: isTablet ? 22 : 20,
              ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isPrimary ? Colors.white : Colors.white,
                fontSize: isTablet ? 16 : 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
