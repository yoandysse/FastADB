import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/services/process_runner.dart';
import '../theme/app_colors.dart';

class LogcatDialog extends StatefulWidget {
  final String adbPath;
  final String deviceSerial;
  final String deviceAlias;

  const LogcatDialog({
    super.key,
    required this.adbPath,
    required this.deviceSerial,
    required this.deviceAlias,
  });

  @override
  State<LogcatDialog> createState() => _LogcatDialogState();
}

class _LogcatDialogState extends State<LogcatDialog> {
  static const _maxLines = 10000;

  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final List<String> _lines = [];
  Process? _process;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;
  bool _starting = true;
  bool _running = false;
  bool _paused = false;
  bool _autoScroll = true;
  String _query = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _startLogcat();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    _stopLogcat();
    super.dispose();
  }

  Future<void> _startLogcat() async {
    if (widget.adbPath.trim().isEmpty) {
      setState(() {
        _starting = false;
        _error = 'ADB is not configured.';
      });
      return;
    }

    try {
      final process = await Process.start(widget.adbPath, [
        '-s',
        widget.deviceSerial,
        'logcat',
        '-v',
        'time',
      ], environment: toolProcessEnvironment());

      _process = process;
      _stdoutSub = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(_appendLine);
      _stderrSub = process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) => _appendLine('[stderr] $line'));

      if (mounted) {
        setState(() {
          _starting = false;
          _running = true;
          _error = null;
        });
      }

      unawaited(
        process.exitCode.then((code) {
          if (!mounted) return;
          setState(() {
            _running = false;
            _paused = false;
            _starting = false;
            if (code != 0 && _error == null) {
              _error = 'Logcat stopped with exit code $code.';
            }
          });
        }),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _running = false;
        _paused = false;
        _error = 'Failed to start logcat: $e';
      });
    }
  }

  void _appendLine(String line) {
    if (!mounted) return;
    if (_paused) return;
    setState(() {
      _lines.add(line);
      if (_lines.length > _maxLines) {
        _lines.removeRange(0, _lines.length - _maxLines);
      }
    });

    if (_autoScroll) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scrollController.hasClients) return;
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      });
    }
  }

  void _stopLogcat() {
    _stdoutSub?.cancel();
    _stderrSub?.cancel();
    _stdoutSub = null;
    _stderrSub = null;
    final process = _process;
    _process = null;
    if (process != null) {
      process.kill();
    }
  }

  List<String> get _visibleLines {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _lines;
    return _lines.where((line) => line.toLowerCase().contains(q)).toList();
  }

  Future<void> _exportLogs() async {
    final text = _visibleLines.join('\n');
    if (text.isEmpty) return;

    final safeAlias = widget.deviceAlias
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final timestamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;

    try {
      final path = await FilePicker.saveFile(
        dialogTitle: 'Export logcat',
        fileName: 'fastadb-logcat-$safeAlias-$timestamp.txt',
        type: FileType.custom,
        allowedExtensions: const ['txt', 'log'],
        bytes: Uint8List.fromList(utf8.encode(text)),
      );
      if (!mounted || path == null) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Logs exported to $path')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final visibleLines = _visibleLines;

    return Dialog(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 980,
          maxHeight: 720,
          minWidth: 760,
          minHeight: 560,
        ),
        child: Column(
          children: [
            _Header(
              title: 'Logcat',
              subtitle: '${widget.deviceAlias} · ${widget.deviceSerial}',
              running: _running,
              paused: _paused,
              onTogglePause: _running
                  ? () => setState(() => _paused = !_paused)
                  : null,
              onClose: () => Navigator.pop(context),
            ),
            Container(height: 1, color: p.divider),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      style: TextStyle(color: p.textPrimary, fontSize: 13),
                      decoration: InputDecoration(
                        prefixIcon: Icon(
                          Icons.search,
                          size: 17,
                          color: p.textSecondary,
                        ),
                        hintText: 'Search logs',
                        hintStyle: TextStyle(
                          color: p.textDisabled,
                          fontSize: 13,
                        ),
                        isDense: true,
                        filled: true,
                        fillColor: p.background,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: p.borderColor),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: p.borderColor),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: p.primaryBlue),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _ToolbarButton(
                    icon: Icons.vertical_align_bottom,
                    label: 'Follow',
                    active: _autoScroll,
                    onTap: () => setState(() => _autoScroll = !_autoScroll),
                  ),
                  const SizedBox(width: 8),
                  _ToolbarButton(
                    icon: Icons.cleaning_services_outlined,
                    label: 'Clear',
                    onTap: () => setState(_lines.clear),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    decoration: BoxDecoration(
                      color: p.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: p.borderColor),
                    ),
                    child: _LogBody(
                      starting: _starting,
                      error: _error,
                      lines: visibleLines,
                      scrollController: _scrollController,
                    ),
                  ),
                  Positioned(
                    right: 28,
                    bottom: 28,
                    child: Tooltip(
                      message: 'Export logs',
                      child: FloatingActionButton.small(
                        onPressed: visibleLines.isEmpty ? null : _exportLogs,
                        backgroundColor: visibleLines.isEmpty
                            ? p.surfaceHighlight
                            : p.primaryBlue,
                        foregroundColor: visibleLines.isEmpty
                            ? p.textDisabled
                            : Colors.white,
                        child: const Icon(Icons.download_outlined, size: 18),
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
}

class _Header extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool running;
  final bool paused;
  final VoidCallback? onTogglePause;
  final VoidCallback onClose;

  const _Header({
    required this.title,
    required this.subtitle,
    required this.running,
    required this.paused,
    required this.onTogglePause,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        children: [
          Icon(Icons.list_alt, size: 18, color: p.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: onTogglePause,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color:
                    (running && !paused ? p.statusConnected : p.statusOffline)
                        .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color:
                      (running && !paused ? p.statusConnected : p.statusOffline)
                          .withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                running ? (paused ? 'Paused' : 'Live') : 'Stopped',
                style: TextStyle(
                  color: running && !paused
                      ? p.statusConnected
                      : p.statusOffline,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          IconButton(
            onPressed: onClose,
            icon: Icon(Icons.close, size: 18, color: p.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ToolbarButton({
    required this.icon,
    required this.label,
    this.active = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final color = active ? p.primaryBlue : p.textSecondary;
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? p.primaryBlue.withValues(alpha: 0.12)
                : p.background,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active
                  ? p.primaryBlue.withValues(alpha: 0.4)
                  : p.borderColor,
            ),
          ),
          child: Icon(icon, size: 17, color: color),
        ),
      ),
    );
  }
}

class _LogBody extends StatelessWidget {
  final bool starting;
  final String? error;
  final List<String> lines;
  final ScrollController scrollController;

  const _LogBody({
    required this.starting,
    required this.error,
    required this.lines,
    required this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);

    if (starting) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }

    if (error != null && lines.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.statusError, fontSize: 13),
          ),
        ),
      );
    }

    if (lines.isEmpty) {
      return Center(
        child: Text(
          'No log lines yet',
          style: TextStyle(color: p.textSecondary, fontSize: 13),
        ),
      );
    }

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 68),
      itemCount: lines.length,
      itemBuilder: (context, index) {
        final line = lines[index];
        return SelectableText(
          line,
          style: TextStyle(
            color: _lineColor(line, p),
            fontFamily: 'monospace',
            fontSize: 11,
            height: 1.35,
          ),
        );
      },
    );
  }

  Color _lineColor(String line, AppPalette p) {
    if (line.contains(' F ') || line.contains('[stderr]')) return p.statusError;
    if (line.contains(' E ')) return p.statusError;
    if (line.contains(' W ')) return p.accent;
    if (line.contains(' I ')) return p.textPrimary;
    return p.textSecondary;
  }
}
