import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import '../services/api_service.dart';
import '../services/storage_service.dart';
import 'history_screen.dart';

class PredictionScreen extends StatefulWidget {
  const PredictionScreen({super.key});

  @override
  State<PredictionScreen> createState() => _PredictionScreenState();
}

class _PredictionScreenState extends State<PredictionScreen>
    with SingleTickerProviderStateMixin {
  static const Color primaryGreen = Color(0xFF66BB6A);
  static const Color lightGreen = Color(0xFF81C784);
  static const Color darkGreen = Color(0xFF2E7D32);

  final ApiService _apiService = ApiService();
  final StorageService _storageService = StorageService();
  final ImagePicker _picker = ImagePicker();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _resultKey = GlobalKey();

  File? _selectedImage;
  File? _resultImage;
  bool _isUploading = false;
  bool _isLoadingResult = false;
  String _status = '';
  String? _jobId;
  int? _teaBudsCount;

  late final AnimationController _animationController;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _initializeAnimations();
  }

  void _initializeAnimations() {
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.elasticOut),
    );

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToResult() {
    Future.delayed(const Duration(milliseconds: 300), () {
      if (_resultKey.currentContext != null) {
        Scrollable.ensureVisible(
          _resultKey.currentContext!,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeInOut,
          alignment: 0.0,
        );
      }
    });
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final image = await _picker.pickImage(source: source, imageQuality: 85);

      if (image != null) {
        setState(() {
          _selectedImage = File(image.path);
          _resultImage = null;
          _status = source == ImageSource.camera
              ? '📸 Photo captured successfully'
              : '✅ Image ready for analysis';
          _jobId = null;
          _teaBudsCount = null;
        });

        _showSnackBar(
          source == ImageSource.camera
              ? 'Photo captured!'
              : 'Image selected successfully!',
          isSuccess: true,
        );
      }
    } catch (e) {
      setState(() {
        _status = '❌ Error: Unable to select image';
      });
      _showSnackBar('Failed to select image', isSuccess: false);
    }
  }

  Future<void> _uploadImage() async {
    if (_selectedImage == null) {
      _showSnackBar('Please select an image first!', isSuccess: false);
      return;
    }

    setState(() {
      _isUploading = true;
      _status = '⬆️ Uploading image...';
      _resultImage = null;
      _teaBudsCount = null;
    });

    try {
      final response =
      await _apiService.uploadImageForPrediction(_selectedImage!);

      setState(() {
        _jobId = response['job_id'];
        _status = '🎯 Analysis started - Job ID: $_jobId';
        _teaBudsCount = response['tea_buds_count'];
        _isUploading = false;
      });

      if (response['status'] == 'completed') {
        await _getResult();
      } else {
        _showSnackBar('Image uploaded! Click "Start Analysis" when ready.',
            isInfo: true);
      }
    } catch (e) {
      setState(() {
        _status = '❌ Upload failed';
        _isUploading = false;
      });
      _showSnackBar('Failed to upload image', isSuccess: false);
    }
  }

  Future<void> _getResult() async {
    if (_jobId == null) {
      _showSnackBar('No analysis in progress', isSuccess: false);
      return;
    }

    setState(() {
      _isLoadingResult = true;
      _status = '🔄 Processing analysis...';
    });

    const maxRetries = 5;
    const retryDelay = Duration(seconds: 2);

    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        print('🔄 Attempt $attempt/$maxRetries to get result for job: $_jobId');

        final appDir = await getApplicationDocumentsDirectory();
        final resultPath = path.join(appDir.path, 'temp_result_$_jobId.jpg');
        final resultFile =
        await _apiService.downloadResultImage(_jobId!, resultPath);

        if (resultFile != null && _selectedImage != null) {
          setState(() {
            _resultImage = resultFile;
            _status = '✨ Analysis complete!';
            _isLoadingResult = false;
          });

          // Auto-scroll to result
          _scrollToResult();

          try {
            await _storageService.saveAnalysis(
              inputImage: _selectedImage!,
              outputImage: resultFile,
              jobId: _jobId,
            );
            _showSnackBar('Analysis saved to history!', isSuccess: true);
          } catch (e) {
            print('Failed to save to history: $e');
            _showSnackBar('Analysis completed successfully!', isSuccess: true);
          }

          return;
        } else {
          if (attempt < maxRetries) {
            setState(() {
              _status =
              '⏳ Processing... Attempt $attempt/$maxRetries (Waiting ${retryDelay.inSeconds}s)';
            });
            print(
                '⏳ Result not ready, waiting ${retryDelay.inSeconds}s before retry...');
            await Future.delayed(retryDelay);
          }
        }
      } catch (e) {
        print('❌ Attempt $attempt failed with error: $e');

        if (e.toString().contains('Result not found')) {
          if (attempt < maxRetries) {
            setState(() {
              _status =
              '⏳ Still processing... Retry $attempt/$maxRetries (${retryDelay.inSeconds}s)';
            });
            print(
                '⏳ 404 error, result not ready. Waiting ${retryDelay.inSeconds}s...');
            await Future.delayed(retryDelay);
            continue;
          } else {
            setState(() {
              _status =
              '❌ Could not retrieve result after $maxRetries attempts';
              _isLoadingResult = false;
            });
            _showSnackBar(
              'Server is still processing. Please try "Get Results" button again.',
              isSuccess: false,
            );
            return;
          }
        } else if (e.toString().contains('SocketException') ||
            e.toString().contains('TimeoutException')) {
          if (attempt < maxRetries) {
            setState(() {
              _status = '🌐 Network issue... Retry $attempt/$maxRetries';
            });
            await Future.delayed(retryDelay);
            continue;
          } else {
            setState(() {
              _status = '❌ Network error after $maxRetries attempts';
              _isLoadingResult = false;
            });
            _showSnackBar('Network error. Please check your connection.',
                isSuccess: false);
            return;
          }
        } else {
          setState(() {
            _status = '❌ Failed to retrieve result';
            _isLoadingResult = false;
          });
          _showSnackBar('Failed to get analysis result', isSuccess: false);
          return;
        }
      }
    }

    setState(() {
      _status = '❌ Could not retrieve result after $maxRetries attempts';
      _isLoadingResult = false;
    });
    _showSnackBar(
      'Analysis is taking longer than expected. Try "Get Results" button again in a moment.',
      isSuccess: false,
    );
  }

  Future<void> _manualGetResult() async {
    await _getResult();
  }

  void _navigateToHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const HistoryScreen()),
    );
  }

  void _showSnackBar(String message,
      {bool isSuccess = false, bool isInfo = false}) {
    Color backgroundColor = isSuccess
        ? primaryGreen
        : isInfo
        ? Colors.blue[400]!
        : Colors.red[400]!;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: _buildAppBar(),
      body: SingleChildScrollView(
        controller: _scrollController,
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_selectedImage != null) ...[
                    _buildSelectedImage(),
                    const SizedBox(height: 20),
                    _buildActionButtons(),
                    if (_status.isNotEmpty) _buildStatusCard(),
                  ],
                  if (_resultImage != null) _buildResultSection(),
                  if (_selectedImage == null) _buildEmptyState(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios_rounded,
            color: darkGreen, size: isTablet ? 28 : 24),
        onPressed: () => Navigator.pop(context),
      ),
      title: Row(
        children: [
          Container(
            width: isTablet ? 40 : 35,
            height: isTablet ? 40 : 35,
            decoration: BoxDecoration(
              gradient:
              const LinearGradient(colors: [lightGreen, primaryGreen]),
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.all(6),
            child: Image.asset(
              'assets/images/logo.png',
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Harvest Analysis',
            style: TextStyle(
              fontSize: isTablet ? 22 : 20,
              fontWeight: FontWeight.bold,
              color: darkGreen,
            ),
          ),
        ],
      ),
      actions: [
        Container(
          margin: const EdgeInsets.only(right: 16),
          decoration: BoxDecoration(
            color: lightGreen.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: IconButton(
            icon: Icon(Icons.history,
                color: primaryGreen, size: isTablet ? 26 : 24),
            onPressed: _navigateToHistory,
            tooltip: 'View History',
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            'Upload Tea Leaf Image',
            style: TextStyle(
              fontSize: isTablet ? 20 : 18,
              fontWeight: FontWeight.w600,
              color: darkGreen,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Choose from gallery or capture a new photo',
            style: TextStyle(
              fontSize: isTablet ? 15 : 13,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: _buildImageSourceButton(
                  onTap: (_isUploading || _isLoadingResult)
                      ? null
                      : () => _pickImage(ImageSource.gallery),
                  icon: Icons.photo_library_rounded,
                  label: 'Gallery',
                  isPrimary: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildImageSourceButton(
                  onTap: (_isUploading || _isLoadingResult)
                      ? null
                      : () => _pickImage(ImageSource.camera),
                  icon: Icons.camera_alt_rounded,
                  label: 'Camera',
                  isPrimary: false,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildImageSourceButton({
    required VoidCallback? onTap,
    required IconData icon,
    required String label,
    required bool isPrimary,
  }) {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: isPrimary ? lightGreen : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isPrimary ? lightGreen : lightGreen.withOpacity(0.3),
          ),
          boxShadow: onTap != null
              ? [
            BoxShadow(
              color: isPrimary
                  ? lightGreen.withOpacity(0.3)
                  : Colors.grey.withOpacity(0.1),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ]
              : [],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isPrimary ? Colors.white : primaryGreen,
              size: isTablet ? 26 : 22,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isPrimary ? Colors.white : darkGreen,
                fontSize: isTablet ? 17 : 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedImage() {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    return ScaleTransition(
      scale: _scaleAnimation,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.15),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              Image.file(
                _selectedImage!,
                height: isTablet ? 350 : 280,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
              Positioned(
                top: 12,
                left: 12,
                child: Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.9),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.image, color: primaryGreen, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        'Input Image',
                        style: TextStyle(
                          color: darkGreen,
                          fontSize: isTablet ? 14 : 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    return Column(
      children: [
        _buildActionButton(
          onPressed: (_isUploading || _isLoadingResult) ? null : _uploadImage,
          label: _isUploading ? 'Uploading...' : 'Start Analysis',
          icon: Icons.cloud_upload_rounded,
          isLoading: _isUploading,
          isPrimary: true,
        ),
        if (_jobId != null && !_isUploading && _resultImage == null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _buildActionButton(
              onPressed: _isLoadingResult ? null : _manualGetResult,
              label: _isLoadingResult ? 'Processing...' : 'Get Results',
              icon: Icons.refresh_rounded,
              isLoading: _isLoadingResult,
              isPrimary: false,
            ),
          ),
      ],
    );
  }

  Widget _buildActionButton({
    required VoidCallback? onPressed,
    required String label,
    required IconData icon,
    required bool isLoading,
    required bool isPrimary,
  }) {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    return GestureDetector(
      onTap: onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        height: isTablet ? 60 : 56,
        decoration: BoxDecoration(
          gradient: isPrimary
              ? const LinearGradient(colors: [primaryGreen, lightGreen])
              : null,
          color: isPrimary ? null : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: isPrimary
              ? null
              : Border.all(color: lightGreen.withOpacity(0.3), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: isPrimary
                  ? lightGreen.withOpacity(onPressed != null ? 0.35 : 0.15)
                  : Colors.grey.withOpacity(onPressed != null ? 0.1 : 0.05),
              blurRadius: isPrimary ? 15 : 10,
              offset: Offset(0, isPrimary ? 8 : 4),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading)
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isPrimary ? Colors.white : primaryGreen,
                  ),
                ),
              )
            else
              Icon(
                icon,
                color: isPrimary ? Colors.white : primaryGreen,
                size: isTablet ? 28 : 24,
              ),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                color: isPrimary ? Colors.white : darkGreen,
                fontSize: isTablet ? 18 : 16,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard() {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: lightGreen.withOpacity(0.2)),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: lightGreen.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.info_outline_rounded,
                color: primaryGreen,
                size: isTablet ? 22 : 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Status',
                    style: TextStyle(
                      fontSize: isTablet ? 13 : 11,
                      color: Colors.grey[600],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _status,
                    style: TextStyle(
                      fontSize: isTablet ? 16 : 14,
                      color: darkGreen,
                      fontWeight: FontWeight.w600,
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

  Widget _buildResultSection() {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    return Padding(
      key: _resultKey,
      padding: const EdgeInsets.only(top: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Divider with label
          Row(
            children: [
              Expanded(
                child: Divider(
                  color: Colors.grey[300],
                  thickness: 1,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: primaryGreen,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.auto_awesome,
                        color: Colors.white,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'AI Analysis Result',
                        style: TextStyle(
                          fontSize: isTablet ? 15 : 13,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Divider(
                  color: Colors.grey[300],
                  thickness: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Tea Buds Count Card
          if (_teaBudsCount != null)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [lightGreen.withOpacity(0.2), primaryGreen.withOpacity(0.1)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: primaryGreen.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: primaryGreen,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.eco_rounded,
                      color: Colors.white,
                      size: isTablet ? 32 : 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total Tea Buds Detected',
                          style: TextStyle(
                            fontSize: isTablet ? 15 : 13,
                            color: Colors.grey[700],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$_teaBudsCount',
                          style: TextStyle(
                            fontSize: isTablet ? 36 : 32,
                            fontWeight: FontWeight.bold,
                            color: darkGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: primaryGreen,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Buds',
                      style: TextStyle(
                        fontSize: isTablet ? 14 : 12,
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 20),

          // Result Image
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: primaryGreen.withOpacity(0.2),
                  blurRadius: 25,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(
                children: [
                  Image.file(
                    _resultImage!,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: primaryGreen.withOpacity(0.95),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.check_circle,
                              color: Colors.white, size: 16),
                          const SizedBox(width: 6),
                          Text(
                            'Analyzed',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: isTablet ? 14 : 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    return SizedBox(
      height: 300,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: lightGreen.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.add_photo_alternate_outlined,
              size: isTablet ? 52 : 48,
              color: primaryGreen,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'No Image Selected',
            style: TextStyle(
              fontSize: isTablet ? 20 : 18,
              fontWeight: FontWeight.w600,
              color: darkGreen,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Select an image to start analysis',
            style: TextStyle(
              fontSize: isTablet ? 16 : 14,
              color: Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }
}