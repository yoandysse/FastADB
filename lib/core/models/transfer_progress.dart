enum TransferStatus { running, complete, error, cancelled }

class TransferProgress {
  final String id;
  final int percentage;
  final String? currentFile;
  final TransferStatus status;
  final String? error;
  final bool isPull;

  const TransferProgress({
    required this.id,
    required this.percentage,
    this.currentFile,
    required this.status,
    this.error,
    required this.isPull,
  });

  bool get isComplete => status == TransferStatus.complete;
  bool get hasError => status == TransferStatus.error;

  TransferProgress copyWith({
    String? id,
    int? percentage,
    String? currentFile,
    TransferStatus? status,
    String? error,
    bool? isPull,
  }) {
    return TransferProgress(
      id: id ?? this.id,
      percentage: percentage ?? this.percentage,
      currentFile: currentFile ?? this.currentFile,
      status: status ?? this.status,
      error: error ?? this.error,
      isPull: isPull ?? this.isPull,
    );
  }

  @override
  String toString() =>
      'TransferProgress(id: $id, percentage: $percentage%, status: $status)';
}
