import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;

import '../../core/services/adb_service.dart';
import '../theme/app_colors.dart';

class ApkInstallDialog extends StatefulWidget {
  final String deviceAlias;
  final String commandTemplate;
  final Future<AdbResult?> Function(String apkPath) onInstall;

  const ApkInstallDialog({
    super.key,
    required this.deviceAlias,
    required this.commandTemplate,
    required this.onInstall,
  });

  @override
  State<ApkInstallDialog> createState() => _ApkInstallDialogState();
}

class _ApkInstallDialogState extends State<ApkInstallDialog> {
  String? _apkPath;
  String? _validationError;
  AdbResult? _result;
  bool _isDragging = false;
  bool _isRunning = false;

  Future<void> _selectApk() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['apk'],
      allowMultiple: false,
    );
    final selectedPath = result?.files.single.path;
    if (selectedPath != null) {
      _setApkPath(selectedPath);
    }
  }

  Future<void> _handleDrop(DropDoneDetails details) async {
    if (details.files.isEmpty) return;

    final apk = details.files
        .where((file) => path.extension(file.path).toLowerCase() == '.apk')
        .firstOrNull;
    if (apk == null) {
      setState(() {
        _apkPath = null;
        _validationError = 'Drop a .apk file';
      });
      return;
    }

    final bookmark = apk.extraAppleBookmark;
    if (bookmark != null && bookmark.isNotEmpty) {
      await DesktopDrop.instance.startAccessingSecurityScopedResource(
        bookmark: bookmark,
      );
    }

    if (!mounted) return;
    _setApkPath(apk.path);
  }

  void _setApkPath(String value) {
    final trimmed = value.trim();
    final isApk = path.extension(trimmed).toLowerCase() == '.apk';
    final exists = trimmed.isNotEmpty && File(trimmed).existsSync();

    setState(() {
      _result = null;
      if (!isApk) {
        _apkPath = null;
        _validationError = 'Select a .apk file';
      } else if (!exists) {
        _apkPath = null;
        _validationError = 'APK file not found';
      } else {
        _apkPath = trimmed;
        _validationError = null;
      }
    });
  }

  Future<void> _install() async {
    final apkPath = _apkPath;
    if (apkPath == null || _isRunning) return;

    setState(() {
      _isRunning = true;
      _result = null;
    });

    final result = await widget.onInstall(apkPath);
    if (!mounted) return;

    setState(() {
      _isRunning = false;
      _result =
          result ??
          AdbResult(success: false, error: 'ADB command did not return output');
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final selectedName = _apkPath == null ? null : path.basename(_apkPath!);

    return DropTarget(
      onDragEntered: (_) => setState(() => _isDragging = true),
      onDragExited: (_) => setState(() => _isDragging = false),
      onDragDone: (details) {
        setState(() => _isDragging = false);
        _handleDrop(details);
      },
      child: Dialog(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 560),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.install_mobile, size: 17, color: p.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Install APK',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _isRunning
                          ? null
                          : () => Navigator.pop(context),
                      icon: Icon(Icons.close, size: 18, color: p.textSecondary),
                    ),
                  ],
                ),
                Text(
                  widget.deviceAlias,
                  style: TextStyle(color: p.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: _isRunning ? null : _selectApk,
                  borderRadius: BorderRadius.circular(8),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: _isDragging
                          ? p.primaryBlue.withValues(alpha: 0.08)
                          : p.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _isDragging ? p.primaryBlue : p.borderColor,
                        width: _isDragging ? 1.5 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          selectedName == null
                              ? Icons.upload_file_outlined
                              : Icons.android,
                          size: 30,
                          color: selectedName == null
                              ? p.textSecondary
                              : p.statusConnected,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          selectedName ?? 'Drag an APK here or click to select',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (_apkPath != null) ...[
                          const SizedBox(height: 5),
                          Text(
                            _apkPath!,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                        if (_validationError != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _validationError!,
                            style: TextStyle(
                              color: p.statusError,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: p.background,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: p.borderColor),
                  ),
                  child: Text(
                    widget.commandTemplate,
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: p.textSecondary,
                    ),
                  ),
                ),
                if (_isRunning || _result != null) ...[
                  const SizedBox(height: 16),
                  Flexible(
                    child: _isRunning
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const CircularProgressIndicator(strokeWidth: 2),
                                const SizedBox(height: 12),
                                Text(
                                  'Installing application...',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : _InstallOutput(result: _result!, p: p),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _isRunning
                          ? null
                          : () => Navigator.pop(context),
                      child: Text(
                        'Cancel',
                        style: TextStyle(color: p.textSecondary),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      key: const ValueKey('install_apk_confirm'),
                      onPressed: _apkPath == null || _isRunning
                          ? null
                          : _install,
                      icon: const Icon(Icons.install_mobile, size: 15),
                      label: const Text('Install application'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: p.primaryBlue,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: p.surfaceHighlight,
                        disabledForegroundColor: p.textDisabled,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InstallOutput extends StatelessWidget {
  final AdbResult result;
  final AppPalette p;

  const _InstallOutput({required this.result, required this.p});

  @override
  Widget build(BuildContext context) {
    final hasOutput = result.message != null && result.message!.isNotEmpty;
    final hasError = result.error != null && result.error!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(
              result.success ? Icons.check_circle_outline : Icons.error_outline,
              size: 14,
              color: result.success ? p.statusConnected : p.statusError,
            ),
            const SizedBox(width: 6),
            Text(
              result.success ? 'Installation completed' : 'Installation failed',
              style: TextStyle(
                color: result.success ? p.statusConnected : p.statusError,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        if (hasOutput || hasError) ...[
          const SizedBox(height: 10),
          Flexible(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.background,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: p.borderColor),
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (hasOutput)
                      SelectableText(
                        result.message!,
                        style: TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          color: p.textPrimary,
                          height: 1.5,
                        ),
                      ),
                    if (hasOutput && hasError) const SizedBox(height: 8),
                    if (hasError)
                      SelectableText(
                        result.error!,
                        style: TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          color: p.statusError,
                          height: 1.5,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
