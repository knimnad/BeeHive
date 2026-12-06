import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:gal/gal.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/analysis_history.dart';

class StorageService {
  static const String _boxName = 'analysis_history';
  static const String _imagesFolderName = 'tea_analysis_images';

  // Initialize Hive
  static Future<void> initialize() async {
    await Hive.initFlutter();
    Hive.registerAdapter(AnalysisHistoryAdapter());
    await Hive.openBox<AnalysisHistory>(_boxName);
  }

  // Get the box
  Box<AnalysisHistory> _getBox() {
    return Hive.box<AnalysisHistory>(_boxName);
  }

  // Get permanent storage directory
  Future<Directory> _getImagesDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final imagesDir = Directory(path.join(appDir.path, _imagesFolderName));

    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }

    return imagesDir;
  }

  // Save analysis (input + output images)
  Future<AnalysisHistory> saveAnalysis({
    required File inputImage,
    required File outputImage,
    String? jobId,
  }) async {
    try {
      final imagesDir = await _getImagesDirectory();
      final timestamp = DateTime.now();
      final id = timestamp.millisecondsSinceEpoch.toString();

      // Copy input image to permanent storage
      final inputFileName = 'input_$id${path.extension(inputImage.path)}';
      final inputPath = path.join(imagesDir.path, inputFileName);
      await inputImage.copy(inputPath);

      // Copy output image to permanent storage
      final outputFileName = 'output_$id${path.extension(outputImage.path)}';
      final outputPath = path.join(imagesDir.path, outputFileName);
      await outputImage.copy(outputPath);

      // Create history entry
      final history = AnalysisHistory(
        id: id,
        inputImagePath: inputPath,
        outputImagePath: outputPath,
        timestamp: timestamp,
        jobId: jobId,
      );

      // Save to Hive
      final box = _getBox();
      await box.put(id, history);

      debugPrint('✅ Analysis saved: $id');
      return history;
    } catch (e) {
      debugPrint('❌ Error saving analysis: $e');
      rethrow;
    }
  }

  // Get all history (sorted by newest first)
  List<AnalysisHistory> getAllHistory() {
    final box = _getBox();
    final histories = box.values.toList();
    histories.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return histories;
  }

  // Get single history by ID
  AnalysisHistory? getHistoryById(String id) {
    final box = _getBox();
    return box.get(id);
  }

  // Delete single history
  Future<void> deleteHistory(String id) async {
    try {
      final box = _getBox();
      final history = box.get(id);

      if (history != null) {
        // Delete image files
        final inputFile = File(history.inputImagePath);
        final outputFile = File(history.outputImagePath);

        if (await inputFile.exists()) {
          await inputFile.delete();
        }
        if (await outputFile.exists()) {
          await outputFile.delete();
        }

        // Delete from database
        await box.delete(id);
        debugPrint('✅ History deleted: $id');
      }
    } catch (e) {
      debugPrint('❌ Error deleting history: $e');
      rethrow;
    }
  }

  // Clear all history
  Future<void> clearAllHistory() async {
    try {
      final box = _getBox();
      final imagesDir = await _getImagesDirectory();

      // Delete all image files
      if (await imagesDir.exists()) {
        await imagesDir.delete(recursive: true);
        await imagesDir.create();
      }

      // Clear database
      await box.clear();
      debugPrint('✅ All history cleared');
    } catch (e) {
      debugPrint('❌ Error clearing history: $e');
      rethrow;
    }
  }

  // Save image to phone gallery with proper permission handling
  Future<bool> saveToGallery(String imagePath, {String? albumName}) async {
    try {
      // Check if Gal package has permission
      final hasAccess = await Gal.hasAccess(toAlbum: true);

      if (!hasAccess) {
        // Request permission through Gal
        final granted = await Gal.requestAccess(toAlbum: true);

        if (!granted) {
          debugPrint('❌ Gallery access denied');
          return false;
        }
      }

      // Save to gallery using Gal
      await Gal.putImage(imagePath, album: albumName ?? 'TeaLens');

      debugPrint('✅ Image saved to gallery');
      return true;
    } on GalException catch (e) {
      debugPrint('❌ Gal error: ${e.type.message}');
      return false;
    } catch (e) {
      debugPrint('❌ Error saving to gallery: $e');
      return false;
    }
  }

  // Manual permission handling
  Future<bool> saveToGalleryWithManualPermission(String imagePath,
      {String? albumName}) async {
    try {
      bool permissionGranted = false;

      if (Platform.isAndroid) {
        // Check Android version
        final androidInfo = await _getAndroidVersion();

        if (androidInfo >= 33) {
          // Android 13+ (API 33+) - No storage permission needed
          permissionGranted = true;
        } else if (androidInfo >= 30) {
          final status = await Permission.storage.request();
          permissionGranted = status.isGranted;
        } else {
          final status = await Permission.storage.request();
          permissionGranted = status.isGranted;
        }
      } else if (Platform.isIOS) {
        final status = await Permission.photos.request();
        permissionGranted = status.isGranted;
      }

      if (!permissionGranted) {
        debugPrint('❌ Storage permission denied');
        return false;
      }

      // Save to gallery using Gal
      await Gal.putImage(imagePath, album: albumName ?? 'TeaLens');

      debugPrint('✅ Image saved to gallery');
      return true;
    } catch (e) {
      debugPrint('❌ Error saving to gallery: $e');
      return false;
    }
  }

  Future<int> _getAndroidVersion() async {
    if (Platform.isAndroid) {
      return 33; 
    }
    return 0;
  }

  // Get storage info
  Future<Map<String, dynamic>> getStorageInfo() async {
    try {
      final box = _getBox();
      final imagesDir = await _getImagesDirectory();

      int totalSize = 0;
      if (await imagesDir.exists()) {
        await for (var entity in imagesDir.list()) {
          if (entity is File) {
            totalSize += await entity.length();
          }
        }
      }

      return {
        'count': box.length,
        'size_bytes': totalSize,
        'size_mb': (totalSize / (1024 * 1024)).toStringAsFixed(2),
      };
    } catch (e) {
      return {'count': 0, 'size_bytes': 0, 'size_mb': '0.00'};
    }
  }
}
