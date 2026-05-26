import 'package:file_picker/file_picker.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../../core/models/file_entry.dart';
import '../../core/models/transfer_progress.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/file_manager_provider.dart';
import '../theme/app_colors.dart';

typedef XFile = PlatformFile;

String _fileManagerText(BuildContext context, String es, String en) {
  final locale = AppLocalizations.of(context)!.localeName;
  return locale.startsWith('es') ? es : en;
}

class FileManagerDialog extends ConsumerStatefulWidget {
  final String adbPath;
  final String deviceSerial;
  final String deviceAlias;

  const FileManagerDialog({
    super.key,
    required this.adbPath,
    required this.deviceSerial,
    required this.deviceAlias,
  });

  @override
  ConsumerState<FileManagerDialog> createState() => _FileManagerDialogState();
}

class _FileManagerDialogState extends ConsumerState<FileManagerDialog> {
  final Set<String> _selectedPaths = {};
  String? _renamingPath;
  bool _showNewFolderInput = false;
  bool _isDragging = false;
  bool _multiSelectMode = false;
  late TextEditingController _renameController;
  late TextEditingController _newFolderController;

  @override
  void initState() {
    super.initState();
    _renameController = TextEditingController();
    _newFolderController = TextEditingController();
  }

  @override
  void dispose() {
    _renameController.dispose();
    _newFolderController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final state = ref.watch(
      fileManagerProvider((widget.deviceSerial, widget.adbPath)),
    );
    final selectedEntries = state.sortedEntries
        .where((entry) => _selectedPaths.contains(entry.path))
        .toList();

    return Dialog.fullscreen(
      backgroundColor: AppPalette.of(context).background,
      child: SafeArea(
        child: DropTarget(
          onDragEntered: (_) => setState(() => _isDragging = true),
          onDragExited: (_) => setState(() => _isDragging = false),
          onDragDone: (details) {
            setState(() => _isDragging = false);
            _handleDroppedFiles(context, ref, details.files);
          },
          child: Column(
            children: [
              _FileManagerHeader(
                title: l.fileManagerTitle,
                deviceAlias: widget.deviceAlias,
                deviceSerial: widget.deviceSerial,
                isLoading: state.isLoading,
                onRefresh: () => ref
                    .read(
                      fileManagerProvider((
                        widget.deviceSerial,
                        widget.adbPath,
                      )).notifier,
                    )
                    .refresh(),
                onClose: () => Navigator.pop(context),
              ),
              Container(height: 1, color: AppPalette.of(context).divider),
              _BreadcrumbBar(
                currentPath: state.currentPath,
                onNavigate: (path) => ref
                    .read(
                      fileManagerProvider((
                        widget.deviceSerial,
                        widget.adbPath,
                      )).notifier,
                    )
                    .navigate(path),
              ),
              Container(height: 1, color: AppPalette.of(context).divider),
              Expanded(
                child: Row(
                  children: [
                    _QuickAccessSidebar(
                      currentPath: state.currentPath,
                      onNavigate: (path) => ref
                          .read(
                            fileManagerProvider((
                              widget.deviceSerial,
                              widget.adbPath,
                            )).notifier,
                          )
                          .navigate(path),
                    ),
                    VerticalDivider(
                      width: 1,
                      color: AppPalette.of(context).divider,
                    ),
                    Expanded(
                      child: _FileListArea(
                        state: state,
                        isDragging: _isDragging,
                        selectedPaths: _selectedPaths,
                        multiSelectMode: _multiSelectMode,
                        renamingPath: _renamingPath,
                        showNewFolderInput: _showNewFolderInput,
                        renameController: _renameController,
                        newFolderController: _newFolderController,
                        onTap: (entry) => _handleFileTap(entry),
                        onDoubleTap: (entry) =>
                            _handleFileDoubleTap(context, ref, entry),
                        onSecondaryTap: (entry, offset) =>
                            _showContextMenu(context, ref, entry, offset),
                        onStartRename: (path) =>
                            _startRename(context, ref, path),
                        onCancelRename: () =>
                            setState(() => _renamingPath = null),
                        onCompleteRename: (oldPath, newName) =>
                            _completeRename(context, ref, oldPath, newName),
                        onShowNewFolder: () =>
                            setState(() => _showNewFolderInput = true),
                        onHideNewFolder: () =>
                            setState(() => _showNewFolderInput = false),
                        onCreateFolder: (name) =>
                            _createFolder(context, ref, name),
                        onSelectAll: () =>
                            _toggleSelectAll(state.sortedEntries),
                      ),
                    ),
                  ],
                ),
              ),
              Container(height: 1, color: AppPalette.of(context).divider),
              _FileManagerToolbar(
                selectedCount: _selectedPaths.length,
                totalCount: state.sortedEntries.length,
                multiSelectMode: _multiSelectMode,
                activeTransfers: state.activeTransfers,
                onUpload: () => _uploadFiles(context, ref),
                onDownload: () => _downloadSelected(ref, state.sortedEntries),
                onNewFolder: () => setState(() => _showNewFolderInput = true),
                onToggleMultiSelect: (value) => setState(() {
                  _multiSelectMode = value;
                  _selectedPaths.clear();
                  _renamingPath = null;
                }),
                onSelectAll: () => _toggleSelectAll(state.sortedEntries),
                onRename: selectedEntries.length == 1
                    ? () => _startRename(
                        context,
                        ref,
                        selectedEntries.single.path,
                      )
                    : null,
                onDelete: selectedEntries.isNotEmpty
                    ? () =>
                          _confirmDeleteSelected(context, ref, selectedEntries)
                    : null,
                onClearSelection: () => setState(_selectedPaths.clear),
                onDismissTransfer: (id) => ref
                    .read(
                      fileManagerProvider((
                        widget.deviceSerial,
                        widget.adbPath,
                      )).notifier,
                    )
                    .dismissTransfer(id),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _handleFileTap(FileEntry entry) {
    setState(() {
      if (_multiSelectMode) {
        if (_selectedPaths.contains(entry.path)) {
          _selectedPaths.remove(entry.path);
        } else {
          _selectedPaths.add(entry.path);
        }
      } else if (_selectedPaths.contains(entry.path) &&
          _selectedPaths.length == 1) {
        _selectedPaths.remove(entry.path);
      } else {
        _selectedPaths
          ..clear()
          ..add(entry.path);
      }
    });
  }

  void _toggleSelectAll(List<FileEntry> entries) {
    setState(() {
      final allSelected =
          entries.isNotEmpty && _selectedPaths.length == entries.length;
      _selectedPaths
        ..clear()
        ..addAll(allSelected ? const <String>[] : entries.map((e) => e.path));
    });
  }

  void _handleFileDoubleTap(
    BuildContext context,
    WidgetRef ref,
    FileEntry entry,
  ) {
    if (entry.isDirectory) {
      ref
          .read(
            fileManagerProvider((widget.deviceSerial, widget.adbPath)).notifier,
          )
          .navigate(entry.path);
      setState(() => _selectedPaths.clear());
    }
  }

  void _showContextMenu(
    BuildContext context,
    WidgetRef ref,
    FileEntry entry,
    Offset offset,
  ) {
    final l = AppLocalizations.of(context)!;
    showMenu(
      context: context,
      position: RelativeRect.fromLTRB(offset.dx, offset.dy, 0, 0),
      items: [
        PopupMenuItem(
          child: Text(l.fileManagerDownload),
          onTap: () {
            setState(() => _selectedPaths.clear());
            setState(() => _selectedPaths.add(entry.path));
            Future.microtask(() => _downloadSelected(ref, [entry]));
          },
        ),
        PopupMenuItem(
          child: Text(l.fileManagerDelete),
          onTap: () => _confirmDelete(context, ref, entry),
        ),
        PopupMenuItem(
          child: Text(l.fileManagerRename),
          onTap: () => _startRename(context, ref, entry.path),
        ),
        PopupMenuItem(
          child: Text(l.fileManagerCopyPath),
          onTap: () {
            Clipboard.setData(ClipboardData(text: entry.path));
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(l.fileManagerCopyPath)));
          },
        ),
      ],
    );
  }

  void _startRename(BuildContext context, WidgetRef ref, String path) {
    FileEntry? entry;
    try {
      entry = ref
          .read(fileManagerProvider((widget.deviceSerial, widget.adbPath)))
          .sortedEntries
          .firstWhere((e) => e.path == path);
    } catch (_) {}

    if (entry == null) return;

    setState(() {
      _renamingPath = path;
      _renameController.text = entry!.name;
    });

    Future.delayed(const Duration(milliseconds: 100), () {
      _renameController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _renameController.text.length,
      );
    });
  }

  void _completeRename(
    BuildContext context,
    WidgetRef ref,
    String oldPath,
    String newName,
  ) {
    if (newName.trim().isEmpty) {
      setState(() => _renamingPath = null);
      return;
    }

    FileEntry? entry;
    try {
      entry = ref
          .read(fileManagerProvider((widget.deviceSerial, widget.adbPath)))
          .sortedEntries
          .firstWhere((e) => e.path == oldPath);
    } catch (_) {}

    if (entry == null) return;

    ref
        .read(
          fileManagerProvider((widget.deviceSerial, widget.adbPath)).notifier,
        )
        .renameEntry(entry, newName)
        .then((result) {
          setState(() => _renamingPath = null);
          if (!context.mounted) return;
          if (!result.success) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(result.error ?? 'Rename failed')),
            );
          }
        });
  }

  void _createFolder(BuildContext context, WidgetRef ref, String name) {
    if (name.trim().isEmpty) {
      setState(() => _showNewFolderInput = false);
      return;
    }

    ref
        .read(
          fileManagerProvider((widget.deviceSerial, widget.adbPath)).notifier,
        )
        .createDirectory(name)
        .then((result) {
          setState(() {
            _showNewFolderInput = false;
            _newFolderController.clear();
          });
          if (!context.mounted) return;
          if (!result.success) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(result.error ?? 'Failed to create folder'),
              ),
            );
          }
        });
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, FileEntry entry) {
    _confirmDeleteSelected(context, ref, [entry]);
  }

  void _confirmDeleteSelected(
    BuildContext context,
    WidgetRef ref,
    List<FileEntry> entries,
  ) {
    final l = AppLocalizations.of(context)!;
    final p = AppPalette.of(context);
    final title = entries.length == 1
        ? l.fileManagerDelete
        : _fileManagerText(context, 'Eliminar elementos', 'Delete items');
    final message = entries.length == 1
        ? l.fileManagerDeleteConfirm(entries.single.name)
        : _fileManagerText(
            context,
            '¿Eliminar ${entries.length} elementos? Esta acción no se puede deshacer.',
            'Delete ${entries.length} items? This cannot be undone.',
          );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.surface,
        title: Text(title, style: TextStyle(color: p.textPrimary)),
        content: Text(message, style: TextStyle(color: p.textSecondary)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppLocalizations.of(context)!.actionCancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _deleteEntries(context, ref, entries);
            },
            child: Text(
              l.fileManagerDelete,
              style: TextStyle(color: p.statusError),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteEntries(
    BuildContext context,
    WidgetRef ref,
    List<FileEntry> entries,
  ) async {
    final notifier = ref.read(
      fileManagerProvider((widget.deviceSerial, widget.adbPath)).notifier,
    );
    final failures = <String>[];

    for (final entry in entries) {
      final result = await notifier.deleteEntry(entry);
      if (!result.success) {
        failures.add(result.error ?? '${entry.name}: delete failed');
      }
    }

    if (!mounted) return;
    setState(() => _selectedPaths.clear());
    if (failures.isNotEmpty && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(failures.join('\n'))));
    }
  }

  Future<void> _uploadFiles(BuildContext context, WidgetRef ref) async {
    final result = await FilePicker.pickFiles(allowMultiple: true);
    if (result == null || result.files.isEmpty) return;

    final notifier = ref.read(
      fileManagerProvider((widget.deviceSerial, widget.adbPath)).notifier,
    );

    final currentPath = ref
        .read(fileManagerProvider((widget.deviceSerial, widget.adbPath)))
        .currentPath;

    for (final file in result.files) {
      if (file.path == null) continue;
      final devicePath = '$currentPath/${p.basename(file.path!)}';
      notifier.startPush(file.path!, devicePath);
    }
  }

  void _downloadSelected(WidgetRef ref, List<FileEntry> entries) async {
    final selectedEntries = entries
        .where((e) => _selectedPaths.contains(e.path))
        .toList();

    if (selectedEntries.isEmpty) return;

    final notifier = ref.read(
      fileManagerProvider((widget.deviceSerial, widget.adbPath)).notifier,
    );

    if (selectedEntries.length == 1) {
      final entry = selectedEntries.first;
      final destPath = await FilePicker.saveFile(
        fileName: entry.name,
        dialogTitle: 'Save ${entry.name}',
      );
      if (destPath != null) {
        notifier.startPull(entry.path, destPath);
      }
    } else {
      final destPath = await FilePicker.getDirectoryPath(
        dialogTitle: 'Download to...',
      );
      if (destPath != null) {
        for (final entry in selectedEntries) {
          notifier.startPull(entry.path, destPath);
        }
      }
    }
  }

  void _handleDroppedFiles(
    BuildContext context,
    WidgetRef ref,
    List<DropItem> files,
  ) {
    final notifier = ref.read(
      fileManagerProvider((widget.deviceSerial, widget.adbPath)).notifier,
    );

    final currentPath = ref
        .read(fileManagerProvider((widget.deviceSerial, widget.adbPath)))
        .currentPath;

    for (final file in files) {
      final devicePath = '$currentPath/${p.basename(file.path)}';
      notifier.startPush(file.path, devicePath);
    }
  }
}

class _FileManagerHeader extends StatelessWidget {
  final String title;
  final String deviceAlias;
  final String deviceSerial;
  final bool isLoading;
  final VoidCallback onRefresh;
  final VoidCallback onClose;

  const _FileManagerHeader({
    required this.title,
    required this.deviceAlias,
    required this.deviceSerial,
    required this.isLoading,
    required this.onRefresh,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      height: 64,
      color: p.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.folder_open, color: p.accent, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '$deviceAlias · $deviceSerial',
                  style: TextStyle(color: p.textSecondary, fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: p.primaryBlue),
            onPressed: isLoading ? null : onRefresh,
          ),
          IconButton(
            icon: Icon(Icons.close, color: p.textSecondary),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

class _BreadcrumbBar extends StatelessWidget {
  final String currentPath;
  final Function(String) onNavigate;

  const _BreadcrumbBar({required this.currentPath, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final parts = currentPath.split('/').where((p) => p.isNotEmpty).toList();

    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            GestureDetector(
              onTap: () => onNavigate('/'),
              child: Text(
                '/',
                style: TextStyle(color: p.primaryBlue, fontSize: 14),
              ),
            ),
            ...List.generate(parts.length, (i) {
              final pathSoFar = '/${parts.sublist(0, i + 1).join('/')}';
              final isLast = i == parts.length - 1;
              return Row(
                children: [
                  Text(
                    ' / ',
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  ),
                  GestureDetector(
                    onTap: isLast ? null : () => onNavigate(pathSoFar),
                    child: Text(
                      parts[i],
                      style: TextStyle(
                        color: isLast ? p.textPrimary : p.primaryBlue,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _QuickAccessSidebar extends StatelessWidget {
  final String currentPath;
  final Function(String) onNavigate;

  const _QuickAccessSidebar({
    required this.currentPath,
    required this.onNavigate,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final l = AppLocalizations.of(context)!;

    final shortcuts = [
      (
        icon: Icons.phone_android,
        label: l.fileManagerQuickInternal,
        path: '/sdcard',
      ),
      (
        icon: Icons.photo_camera,
        label: l.fileManagerQuickCamera,
        path: '/sdcard/DCIM',
      ),
      (
        icon: Icons.download,
        label: l.fileManagerQuickDownloads,
        path: '/sdcard/Download',
      ),
      (
        icon: Icons.folder_special,
        label: l.fileManagerQuickTemp,
        path: '/data/local/tmp',
      ),
    ];

    return SizedBox(
      width: 250,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: shortcuts.map((s) {
          final selected = currentPath == s.path;
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: selected ? p.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                hoverColor: p.surface,
                onTap: () => onNavigate(s.path),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(s.icon, size: 18, color: p.accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          s.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: selected ? p.primaryBlue : p.textPrimary,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _FileListArea extends StatelessWidget {
  final FileManagerState state;
  final bool isDragging;
  final Set<String> selectedPaths;
  final bool multiSelectMode;
  final String? renamingPath;
  final bool showNewFolderInput;
  final TextEditingController renameController;
  final TextEditingController newFolderController;
  final Function(FileEntry) onTap;
  final Function(FileEntry) onDoubleTap;
  final Function(FileEntry, Offset) onSecondaryTap;
  final Function(String) onStartRename;
  final VoidCallback onCancelRename;
  final Function(String, String) onCompleteRename;
  final VoidCallback onShowNewFolder;
  final VoidCallback onHideNewFolder;
  final Function(String) onCreateFolder;
  final VoidCallback onSelectAll;

  const _FileListArea({
    required this.state,
    required this.isDragging,
    required this.selectedPaths,
    required this.multiSelectMode,
    required this.renamingPath,
    required this.showNewFolderInput,
    required this.renameController,
    required this.newFolderController,
    required this.onTap,
    required this.onDoubleTap,
    required this.onSecondaryTap,
    required this.onStartRename,
    required this.onCancelRename,
    required this.onCompleteRename,
    required this.onShowNewFolder,
    required this.onHideNewFolder,
    required this.onCreateFolder,
    required this.onSelectAll,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final l = AppLocalizations.of(context)!;

    return Container(
      decoration: isDragging
          ? BoxDecoration(
              border: Border.all(color: p.primaryBlue, width: 2),
              color: p.surface.withValues(alpha: 0.5),
            )
          : null,
      child: Column(
        children: [
          _FileListHeader(
            multiSelectMode: multiSelectMode,
            allSelected:
                state.sortedEntries.isNotEmpty &&
                selectedPaths.length == state.sortedEntries.length,
            onSelectAll: onSelectAll,
            onSortChanged: (_) {},
          ),
          Expanded(
            child: state.isLoading
                ? Center(child: CircularProgressIndicator(color: p.accent))
                : state.isPermissionDenied
                ? Center(
                    child: Text(
                      l.fileManagerPermissionDenied,
                      style: TextStyle(color: p.textSecondary),
                      textAlign: TextAlign.center,
                    ),
                  )
                : state.sortedEntries.isEmpty
                ? Center(
                    child: Text(
                      l.fileManagerEmpty,
                      style: TextStyle(color: p.textSecondary),
                    ),
                  )
                : Stack(
                    children: [
                      if (state.error != null)
                        Container(
                          color: p.statusError.withValues(alpha: 0.1),
                          child: Center(
                            child: Text(
                              state.error ?? 'Error',
                              style: TextStyle(color: p.statusError),
                            ),
                          ),
                        )
                      else
                        ListView.builder(
                          itemCount:
                              state.sortedEntries.length +
                              (showNewFolderInput ? 1 : 0),
                          itemBuilder: (ctx, idx) {
                            if (showNewFolderInput && idx == 0) {
                              return Padding(
                                padding: const EdgeInsets.all(8),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.folder,
                                      color: p.accent,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: newFolderController,
                                        decoration: InputDecoration(
                                          hintText: l.fileManagerNewFolderHint,
                                          border: OutlineInputBorder(
                                            borderSide: BorderSide(
                                              color: p.primaryBlue,
                                            ),
                                          ),
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 4,
                                              ),
                                        ),
                                        onSubmitted: (name) {
                                          onCreateFolder(name);
                                        },
                                        onEditingComplete: () {
                                          onCreateFolder(
                                            newFolderController.text,
                                          );
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 32,
                                      height: 32,
                                      child: IconButton(
                                        tooltip: l.actionCreate,
                                        padding: EdgeInsets.zero,
                                        icon: Icon(
                                          Icons.check,
                                          size: 16,
                                          color: p.accent,
                                        ),
                                        onPressed: () => onCreateFolder(
                                          newFolderController.text,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    SizedBox(
                                      width: 32,
                                      height: 32,
                                      child: IconButton(
                                        padding: EdgeInsets.zero,
                                        icon: Icon(
                                          Icons.close,
                                          size: 16,
                                          color: p.textSecondary,
                                        ),
                                        onPressed: onHideNewFolder,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }

                            final entryIdx = showNewFolderInput ? idx - 1 : idx;
                            final entry = state.sortedEntries[entryIdx];
                            final isSelected = selectedPaths.contains(
                              entry.path,
                            );
                            final isRenaming = renamingPath == entry.path;

                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => onTap(entry),
                              onDoubleTap: () => onDoubleTap(entry),
                              onSecondaryTapDown: (details) =>
                                  onSecondaryTap(entry, details.globalPosition),
                              child: Container(
                                color: isSelected
                                    ? p.primaryBlue.withValues(alpha: 0.2)
                                    : null,
                                child: isRenaming
                                    ? Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: Row(
                                          children: [
                                            Icon(
                                              entry.isDirectory
                                                  ? Icons.folder
                                                  : Icons.description_outlined,
                                              color: entry.isDirectory
                                                  ? p.accent
                                                  : p.textSecondary,
                                              size: 16,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              flex: 4,
                                              child: TextField(
                                                controller: renameController,
                                                decoration: InputDecoration(
                                                  border: OutlineInputBorder(
                                                    borderSide: BorderSide(
                                                      color: p.primaryBlue,
                                                    ),
                                                  ),
                                                  contentPadding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 4,
                                                      ),
                                                ),
                                                onSubmitted: (newName) {
                                                  onCompleteRename(
                                                    entry.path,
                                                    newName,
                                                  );
                                                },
                                              ),
                                            ),
                                            const Spacer(),
                                            SizedBox(
                                              width: 32,
                                              height: 32,
                                              child: IconButton(
                                                tooltip: l.actionSave,
                                                padding: EdgeInsets.zero,
                                                icon: Icon(
                                                  Icons.check,
                                                  size: 16,
                                                  color: p.accent,
                                                ),
                                                onPressed: () =>
                                                    onCompleteRename(
                                                      entry.path,
                                                      renameController.text,
                                                    ),
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            SizedBox(
                                              width: 32,
                                              height: 32,
                                              child: IconButton(
                                                padding: EdgeInsets.zero,
                                                icon: Icon(
                                                  Icons.close,
                                                  size: 16,
                                                  color: p.textSecondary,
                                                ),
                                                onPressed: onCancelRename,
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : _FileRow(
                                        entry: entry,
                                        isSelected: isSelected,
                                        showCheckbox: multiSelectMode,
                                        onCheckboxChanged: (_) => onTap(entry),
                                      ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _FileListHeader extends StatelessWidget {
  final bool multiSelectMode;
  final bool allSelected;
  final VoidCallback onSelectAll;
  final Function(FileSortField) onSortChanged;

  const _FileListHeader({
    required this.multiSelectMode,
    required this.allSelected,
    required this.onSelectAll,
    required this.onSortChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final l = AppLocalizations.of(context)!;
    return Container(
      height: 32,
      color: p.surface,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          if (multiSelectMode)
            SizedBox(
              width: 36,
              child: Checkbox(
                value: allSelected,
                onChanged: (_) => onSelectAll(),
              ),
            ),
          Expanded(
            flex: 4,
            child: Text(
              l.fileManagerColName,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              l.fileManagerColSize,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.right,
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              l.fileManagerColModified,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  final FileEntry entry;
  final bool isSelected;
  final bool showCheckbox;
  final ValueChanged<bool?> onCheckboxChanged;

  const _FileRow({
    required this.entry,
    required this.isSelected,
    required this.showCheckbox,
    required this.onCheckboxChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          if (showCheckbox)
            SizedBox(
              width: 36,
              child: Checkbox(value: isSelected, onChanged: onCheckboxChanged),
            ),
          Icon(
            _getFileIcon(),
            size: 16,
            color: entry.isDirectory ? p.accent : p.textSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 4,
            child: Text(
              entry.name,
              style: TextStyle(color: p.textPrimary, fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              _formatSize(),
              style: TextStyle(color: p.textSecondary, fontSize: 12),
              textAlign: TextAlign.right,
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              _formatDate(),
              style: TextStyle(color: p.textSecondary, fontSize: 12),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  IconData _getFileIcon() {
    if (entry.isDirectory) return Icons.folder;
    if (entry.isSymlink) return Icons.link;

    final ext = entry.extension;
    return switch (ext) {
      'jpg' || 'jpeg' || 'png' || 'gif' || 'webp' => Icons.image_outlined,
      'mp4' || 'mkv' || 'avi' || 'mov' => Icons.video_file_outlined,
      'mp3' || 'wav' || 'flac' || 'aac' => Icons.audio_file_outlined,
      'apk' => Icons.android,
      'zip' || 'rar' || '7z' => Icons.folder_zip_outlined,
      _ => Icons.description_outlined,
    };
  }

  String _formatSize() {
    if (entry.isDirectory) return '';
    final size = entry.sizeBytes ?? 0;
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    if (size < 1024 * 1024 * 1024) {
      return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(size / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  String _formatDate() {
    if (entry.modified == null) return '';
    return '${entry.modified!.month}/${entry.modified!.day} ${entry.modified!.year}';
  }
}

class _FileManagerToolbar extends StatelessWidget {
  final int selectedCount;
  final int totalCount;
  final bool multiSelectMode;
  final List<TransferProgress> activeTransfers;
  final VoidCallback onUpload;
  final VoidCallback onDownload;
  final VoidCallback onNewFolder;
  final ValueChanged<bool> onToggleMultiSelect;
  final VoidCallback onSelectAll;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;
  final VoidCallback onClearSelection;
  final Function(String) onDismissTransfer;

  const _FileManagerToolbar({
    required this.selectedCount,
    required this.totalCount,
    required this.multiSelectMode,
    required this.activeTransfers,
    required this.onUpload,
    required this.onDownload,
    required this.onNewFolder,
    required this.onToggleMultiSelect,
    required this.onSelectAll,
    required this.onRename,
    required this.onDelete,
    required this.onClearSelection,
    required this.onDismissTransfer,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final l = AppLocalizations.of(context)!;
    final selectionText = _fileManagerText(
      context,
      'Selección múltiple',
      'Multi-select',
    );
    final selectedText = _fileManagerText(
      context,
      '$selectedCount seleccionados',
      '$selectedCount selected',
    );

    return Container(
      height: 56,
      color: p.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Switch(value: multiSelectMode, onChanged: onToggleMultiSelect),
              Text(selectionText, style: TextStyle(color: p.textPrimary)),
            ],
          ),
          const SizedBox(width: 12),
          if (multiSelectMode) ...[
            OutlinedButton.icon(
              onPressed: totalCount > 0 ? onSelectAll : null,
              icon: const Icon(Icons.select_all),
              label: Text(_fileManagerText(context, 'Todos', 'All')),
            ),
            const SizedBox(width: 8),
          ],
          ElevatedButton.icon(
            onPressed: onUpload,
            icon: const Icon(Icons.upload),
            label: Text(l.fileManagerUpload),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed: selectedCount > 0 ? onDownload : null,
            icon: const Icon(Icons.download),
            label: Text(l.fileManagerDownload),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: onNewFolder,
            icon: const Icon(Icons.create_new_folder),
            label: Text(l.fileManagerNewFolder),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: onRename,
            icon: const Icon(Icons.edit_outlined),
            label: Text(l.fileManagerRename),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline),
            label: Text(l.fileManagerDelete),
          ),
          if (selectedCount > 0) ...[
            const SizedBox(width: 8),
            Text(selectedText, style: TextStyle(color: p.textSecondary)),
            IconButton(
              tooltip: _fileManagerText(
                context,
                'Limpiar selección',
                'Clear selection',
              ),
              onPressed: onClearSelection,
              icon: const Icon(Icons.close),
            ),
          ],
          const Spacer(),
          if (activeTransfers.isNotEmpty)
            SizedBox(
              width: 300,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: activeTransfers.length,
                itemBuilder: (ctx, idx) {
                  final transfer = activeTransfers[idx];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        border: Border.all(color: p.divider),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 120,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                LinearProgressIndicator(
                                  value: transfer.percentage / 100,
                                  minHeight: 4,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${transfer.percentage}%',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (transfer.isComplete || transfer.hasError)
                            SizedBox(
                              width: 32,
                              height: 32,
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                iconSize: 16,
                                icon: const Icon(Icons.close),
                                onPressed: () => onDismissTransfer(transfer.id),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
