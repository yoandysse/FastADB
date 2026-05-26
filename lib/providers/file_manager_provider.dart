import 'dart:async';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:path/path.dart' as p;
import '../core/models/file_entry.dart';
import '../core/models/transfer_progress.dart';
import '../core/services/adb_service.dart';

enum FileSortField { name, size, modified }

class FileManagerState {
  final String currentPath;
  final List<FileEntry> entries;
  final bool isLoading;
  final String? error;
  final bool isPermissionDenied;
  final List<TransferProgress> activeTransfers;
  final List<String> navigationHistory;
  final FileSortField sortField;
  final bool sortAscending;

  const FileManagerState({
    this.currentPath = '/sdcard',
    this.entries = const [],
    this.isLoading = false,
    this.error,
    this.isPermissionDenied = false,
    this.activeTransfers = const [],
    this.navigationHistory = const [],
    this.sortField = FileSortField.name,
    this.sortAscending = true,
  });

  FileManagerState copyWith({
    String? currentPath,
    List<FileEntry>? entries,
    bool? isLoading,
    String? error,
    bool? isPermissionDenied,
    List<TransferProgress>? activeTransfers,
    List<String>? navigationHistory,
    FileSortField? sortField,
    bool? sortAscending,
  }) {
    return FileManagerState(
      currentPath: currentPath ?? this.currentPath,
      entries: entries ?? this.entries,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      isPermissionDenied: isPermissionDenied ?? this.isPermissionDenied,
      activeTransfers: activeTransfers ?? this.activeTransfers,
      navigationHistory: navigationHistory ?? this.navigationHistory,
      sortField: sortField ?? this.sortField,
      sortAscending: sortAscending ?? this.sortAscending,
    );
  }

  List<FileEntry> get sortedEntries {
    final sorted = [...entries];

    sorted.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }

      final comparison = switch (sortField) {
        FileSortField.name => a.name.compareTo(b.name),
        FileSortField.size => (a.sizeBytes ?? 0).compareTo(b.sizeBytes ?? 0),
        FileSortField.modified => (a.modified ?? DateTime(2000)).compareTo(
          b.modified ?? DateTime(2000),
        ),
      };

      return sortAscending ? comparison : -comparison;
    });

    return sorted;
  }
}

class FileManagerNotifier extends StateNotifier<FileManagerState> {
  final String serial;
  final String adbPath;
  late final AdbService _adb;
  final List<StreamSubscription> _transferSubs = [];
  final List<Process> _processes = [];

  FileManagerNotifier({required this.serial, required this.adbPath})
    : super(const FileManagerState()) {
    _adb = AdbService(adbPath: adbPath);
    _initialize();
  }

  Future<void> _initialize() async {
    await navigate('/sdcard');
  }

  Future<void> navigate(String path) async {
    state = state.copyWith(
      isLoading: true,
      error: null,
      isPermissionDenied: false,
    );

    try {
      final entries = await _adb.listFiles(serial, path);
      final newHistory = [...state.navigationHistory];
      if (newHistory.isEmpty || newHistory.last != path) {
        newHistory.add(path);
      }
      state = state.copyWith(
        currentPath: path,
        entries: entries,
        isLoading: false,
        navigationHistory: newHistory,
      );
    } catch (e) {
      if (e.toString().contains('PermissionDeniedException')) {
        state = state.copyWith(
          isLoading: false,
          isPermissionDenied: true,
          entries: const [],
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          error: e.toString(),
          entries: const [],
        );
      }
    }
  }

  Future<void> refresh() async {
    await navigate(state.currentPath);
  }

  Future<void> goBack() async {
    if (state.navigationHistory.length > 1) {
      final history = [...state.navigationHistory];
      history.removeLast();
      final previousPath = history.last;
      state = state.copyWith(navigationHistory: history);
      await navigate(previousPath);
    }
  }

  Future<void> goUp() async {
    final parent = p.dirname(state.currentPath);
    if (parent != state.currentPath) {
      await navigate(parent);
    }
  }

  Future<AdbResult> deleteEntry(FileEntry entry) async {
    final result = await _adb.deleteFile(
      serial,
      entry.path,
      recursive: entry.isDirectory,
    );
    if (result.success) {
      await refresh();
    }
    return result;
  }

  Future<AdbResult> createDirectory(String name) async {
    final newPath = '${state.currentPath}/$name';
    final result = await _adb.createDirectory(serial, newPath);
    if (result.success) {
      await refresh();
    }
    return result;
  }

  Future<AdbResult> renameEntry(FileEntry entry, String newName) async {
    final newPath = '${state.currentPath}/$newName';
    final result = await _adb.renameFile(serial, entry.path, newPath);
    if (result.success) {
      await refresh();
    }
    return result;
  }

  void startPull(String devicePath, String localPath) {
    final sub = _adb
        .pullFile(serial, devicePath, localPath)
        .listen(
          (progress) => _updateTransfer(progress),
          onError: (e) {
            _updateTransfer(
              TransferProgress(
                id: _generateTransferId(),
                percentage: 0,
                status: TransferStatus.error,
                error: e.toString(),
                isPull: true,
              ),
            );
          },
          onDone: () {},
        );
    _transferSubs.add(sub);
  }

  void startPush(String localPath, String devicePath) {
    final sub = _adb
        .pushFile(serial, localPath, devicePath)
        .listen(
          (progress) {
            _updateTransfer(progress);
            if (progress.isComplete) {
              unawaited(refresh());
            }
          },
          onError: (e) {
            _updateTransfer(
              TransferProgress(
                id: _generateTransferId(),
                percentage: 0,
                status: TransferStatus.error,
                error: e.toString(),
                isPull: false,
              ),
            );
          },
          onDone: () {},
        );
    _transferSubs.add(sub);
  }

  void _updateTransfer(TransferProgress progress) {
    final transfers = [...state.activeTransfers];
    final idx = transfers.indexWhere((t) => t.id == progress.id);
    if (idx >= 0) {
      transfers[idx] = progress;
    } else {
      transfers.add(progress);
    }
    state = state.copyWith(activeTransfers: transfers);
  }

  void setSortField(FileSortField field) {
    if (state.sortField == field) {
      state = state.copyWith(sortAscending: !state.sortAscending);
    } else {
      state = state.copyWith(sortField: field, sortAscending: true);
    }
  }

  void dismissTransfer(String id) {
    state = state.copyWith(
      activeTransfers: state.activeTransfers.where((t) => t.id != id).toList(),
    );
  }

  String _generateTransferId() {
    return const Uuid().v4();
  }

  @override
  void dispose() {
    for (final sub in _transferSubs) {
      sub.cancel();
    }
    for (final proc in _processes) {
      proc.kill();
    }
    super.dispose();
  }
}

final fileManagerProvider = StateNotifierProvider.autoDispose
    .family<FileManagerNotifier, FileManagerState, (String, String)>(
      (ref, args) => FileManagerNotifier(serial: args.$1, adbPath: args.$2),
    );
