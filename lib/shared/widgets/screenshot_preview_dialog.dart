import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/services/adb_service.dart';
import '../theme/app_colors.dart';

class ScreenshotPreviewDialog extends StatefulWidget {
  final String deviceAlias;
  final Future<AdbScreenshotResult> Function() onCapture;

  const ScreenshotPreviewDialog({
    super.key,
    required this.deviceAlias,
    required this.onCapture,
  });

  @override
  State<ScreenshotPreviewDialog> createState() =>
      _ScreenshotPreviewDialogState();
}

class _ScreenshotPreviewDialogState extends State<ScreenshotPreviewDialog> {
  Uint8List? _bytes;
  String? _error;
  bool _isCapturing = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _capture();
  }

  Future<void> _capture() async {
    setState(() {
      _isCapturing = true;
      _error = null;
    });

    final result = await widget.onCapture();
    if (!mounted) return;

    setState(() {
      _isCapturing = false;
      _bytes = result.bytes;
      _error = result.success ? null : result.error ?? 'Screenshot failed';
    });
  }

  Future<void> _save() async {
    final bytes = _bytes;
    if (bytes == null || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      final outputPath = await FilePicker.saveFile(
        dialogTitle: 'Save screenshot',
        fileName: _defaultFileName(),
        type: FileType.custom,
        allowedExtensions: const ['png'],
      );

      if (outputPath != null) {
        final normalized = outputPath.toLowerCase().endsWith('.png')
            ? outputPath
            : '$outputPath.png';
        await File(normalized).writeAsBytes(bytes, flush: true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Screenshot saved to $normalized')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Failed to save screenshot: $e');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _defaultFileName() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    final date =
        '${now.year}-${two(now.month)}-${two(now.day)}_${two(now.hour)}-${two(now.minute)}-${two(now.second)}';
    return 'fastadb_screenshot_$date.png';
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final bytes = _bytes;
    final canSave = bytes != null && !_isCapturing && !_isSaving;

    return Dialog(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.photo_camera_outlined, size: 17, color: p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Screenshot',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                    icon: Icon(Icons.close, size: 18, color: p.textSecondary),
                  ),
                ],
              ),
              Text(
                widget.deviceAlias,
                style: TextStyle(color: p.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 260),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: p.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: p.borderColor),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _isCapturing
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(strokeWidth: 2),
                            const SizedBox(height: 12),
                            Text(
                              'Taking screenshot...',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        )
                      : bytes != null
                      ? InteractiveViewer(
                          minScale: 0.5,
                          maxScale: 4,
                          child: Image.memory(
                            bytes,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                          ),
                        )
                      : Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _error ?? 'Screenshot failed',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.statusError,
                              fontSize: 13,
                            ),
                          ),
                        ),
                ),
              ),
              if (_error != null && bytes != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(color: p.statusError, fontSize: 12),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: _isCapturing || _isSaving ? null : _capture,
                    icon: const Icon(Icons.refresh, size: 15),
                    label: const Text('Repeat'),
                    style: TextButton.styleFrom(foregroundColor: p.primaryBlue),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: canSave ? _save : null,
                    icon: Icon(
                      _isSaving ? Icons.hourglass_empty : Icons.save_alt,
                      size: 15,
                    ),
                    label: Text(_isSaving ? 'Saving...' : 'Save'),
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
    );
  }
}
