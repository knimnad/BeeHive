import 'package:hive/hive.dart';

part 'analysis_history.g.dart';

@HiveType(typeId: 0)
class AnalysisHistory extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String inputImagePath;

  @HiveField(2)
  final String outputImagePath;

  @HiveField(3)
  final DateTime timestamp;

  @HiveField(4)
  final String? jobId;

  AnalysisHistory({
    required this.id,
    required this.inputImagePath,
    required this.outputImagePath,
    required this.timestamp,
    this.jobId,
  });

  // Helper method to format date
  String get formattedDate {
    final now = DateTime.now();
    final difference = now.difference(timestamp);

    if (difference.inDays == 0) {
      if (difference.inHours == 0) {
        if (difference.inMinutes == 0) {
          return 'Just now';
        }
        return '${difference.inMinutes}m ago';
      }
      return '${difference.inHours}h ago';
    } else if (difference.inDays == 1) {
      return 'Yesterday';
    } else if (difference.inDays < 7) {
      return '${difference.inDays}d ago';
    } else {
      return '${timestamp.day}/${timestamp.month}/${timestamp.year}';
    }
  }
}
