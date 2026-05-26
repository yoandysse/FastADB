class FileEntry {
  final String name;
  final String path;
  final bool isDirectory;
  final bool isSymlink;
  final String? symlinkTarget;
  final int? sizeBytes;
  final String? permissions;
  final DateTime? modified;

  const FileEntry({
    required this.name,
    required this.path,
    required this.isDirectory,
    this.isSymlink = false,
    this.symlinkTarget,
    this.sizeBytes,
    this.permissions,
    this.modified,
  });

  bool get isHidden => name.startsWith('.');

  String get extension {
    if (isDirectory) return '';
    if (!name.contains('.')) return '';
    return name.split('.').last.toLowerCase();
  }

  FileEntry copyWith({
    String? name,
    String? path,
    bool? isDirectory,
    bool? isSymlink,
    String? symlinkTarget,
    int? sizeBytes,
    String? permissions,
    DateTime? modified,
  }) {
    return FileEntry(
      name: name ?? this.name,
      path: path ?? this.path,
      isDirectory: isDirectory ?? this.isDirectory,
      isSymlink: isSymlink ?? this.isSymlink,
      symlinkTarget: symlinkTarget ?? this.symlinkTarget,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      permissions: permissions ?? this.permissions,
      modified: modified ?? this.modified,
    );
  }

  @override
  String toString() =>
      'FileEntry(name: $name, path: $path, isDir: $isDirectory, size: $sizeBytes)';
}
