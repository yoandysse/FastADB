import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/services/process_runner.dart';
import '../theme/app_colors.dart';

class ShellDialog extends StatefulWidget {
  final String adbPath;
  final String deviceSerial;
  final String deviceAlias;

  const ShellDialog({
    super.key,
    required this.adbPath,
    required this.deviceSerial,
    required this.deviceAlias,
  });

  @override
  State<ShellDialog> createState() => _ShellDialogState();
}

class _ShellDialogState extends State<ShellDialog> {
  static const _maxLines = 5000;

  final _commandController = TextEditingController();
  final _scrollController = ScrollController();
  final List<String> _lines = [];
  Process? _process;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;
  bool _starting = true;
  bool _running = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _startShell();
  }

  @override
  void dispose() {
    _commandController.dispose();
    _scrollController.dispose();
    _stopShell();
    super.dispose();
  }

  Future<void> _startShell() async {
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
        'shell',
      ], environment: toolProcessEnvironment());

      _process = process;
      _stdoutSub = process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(_appendLine);
      _stderrSub = process.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen((line) => _appendLine('[stderr] $line'));

      if (mounted) {
        setState(() {
          _starting = false;
          _running = true;
          _error = null;
          _lines.add('Connected to ${widget.deviceSerial}');
        });
      }

      unawaited(
        process.exitCode.then((code) {
          if (!mounted) return;
          setState(() {
            _running = false;
            _starting = false;
            if (code != 0 && _error == null) {
              _error = 'Shell stopped with exit code $code.';
              _lines.add(_error!);
            }
          });
        }),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _running = false;
        _error = 'Failed to start shell: $e';
      });
    }
  }

  void _appendLine(String line) {
    if (!mounted) return;
    setState(() {
      _lines.add(line);
      if (_lines.length > _maxLines) {
        _lines.removeRange(0, _lines.length - _maxLines);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  void _sendCommand() {
    final command = _commandController.text.trim();
    if (command.isEmpty || !_running || _process == null) return;

    _appendLine('\$ $command');
    _process!.stdin.writeln(command);
    _commandController.clear();
  }

  void _stopShell() {
    _stdoutSub?.cancel();
    _stderrSub?.cancel();
    _stdoutSub = null;
    _stderrSub = null;
    final process = _process;
    _process = null;
    if (process != null) {
      try {
        process.stdin.writeln('exit');
      } catch (_) {
        // Process may already be gone.
      }
      process.kill();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);

    return Dialog(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 920,
          maxHeight: 680,
          minWidth: 720,
          minHeight: 520,
        ),
        child: Column(
          children: [
            _ShellHeader(
              subtitle: '${widget.deviceAlias} · ${widget.deviceSerial}',
              running: _running,
              onClose: () => Navigator.pop(context),
            ),
            Container(height: 1, color: p.divider),
            Expanded(
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                decoration: BoxDecoration(
                  color: p.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.borderColor),
                ),
                child: _ShellBody(
                  starting: _starting,
                  error: _error,
                  lines: _lines,
                  scrollController: _scrollController,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commandController,
                      enabled: _running,
                      onSubmitted: (_) => _sendCommand(),
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontFamily: 'monospace',
                      ),
                      decoration: InputDecoration(
                        prefixIcon: Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: p.textSecondary,
                        ),
                        hintText: _running
                            ? 'Type a shell command'
                            : 'Shell is stopped',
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
                  _ShellIconButton(
                    icon: Icons.cleaning_services_outlined,
                    tooltip: 'Clear',
                    onTap: () => setState(_lines.clear),
                  ),
                  const SizedBox(width: 8),
                  _ShellIconButton(
                    icon: Icons.send_outlined,
                    tooltip: 'Send',
                    enabled: _running,
                    onTap: _sendCommand,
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

class _ShellHeader extends StatelessWidget {
  final String subtitle;
  final bool running;
  final VoidCallback onClose;

  const _ShellHeader({
    required this.subtitle,
    required this.running,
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
          Icon(Icons.terminal, size: 18, color: p.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Shell',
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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: (running ? p.statusConnected : p.statusOffline).withValues(
                alpha: 0.12,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: (running ? p.statusConnected : p.statusOffline)
                    .withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              running ? 'Connected' : 'Stopped',
              style: TextStyle(
                color: running ? p.statusConnected : p.statusOffline,
                fontSize: 11,
                fontWeight: FontWeight.w600,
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

class _ShellBody extends StatelessWidget {
  final bool starting;
  final String? error;
  final List<String> lines;
  final ScrollController scrollController;

  const _ShellBody({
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

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.all(12),
      itemCount: lines.length,
      itemBuilder: (context, index) {
        final line = lines[index];
        return SelectableText(
          line,
          style: TextStyle(
            color: _lineColor(line, p),
            fontFamily: 'monospace',
            fontSize: 12,
            height: 1.35,
          ),
        );
      },
    );
  }

  Color _lineColor(String line, AppPalette p) {
    if (line.startsWith('\$')) return p.primaryBlue;
    if (line.startsWith('[stderr]') || line.contains('not found')) {
      return p.statusError;
    }
    return p.textPrimary;
  }
}

class _ShellIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  const _ShellIconButton({
    required this.icon,
    required this.tooltip,
    this.enabled = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: enabled
                ? p.primaryBlue.withValues(alpha: 0.12)
                : p.background,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: enabled
                  ? p.primaryBlue.withValues(alpha: 0.35)
                  : p.borderColor,
            ),
          ),
          child: Icon(
            icon,
            size: 17,
            color: enabled ? p.primaryBlue : p.textDisabled,
          ),
        ),
      ),
    );
  }
}
