import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/errors/error_log.dart';
import '../../../core/errors/error_messages.dart';
import '../../../core/errors/inline_error.dart';
import '../data/history_repository.dart';

/// UTC bounds covering whole local days: [start] from midnight, [end] to its last moment.
({String? startAt, String? endAt}) exportRange(DateTime? start, DateTime? end) => (
      startAt: start == null ? null : DateTime(start.year, start.month, start.day).toUtc().toIso8601String(),
      endAt: end == null
          ? null
          : DateTime(end.year, end.month, end.day + 1)
              .subtract(const Duration(milliseconds: 1))
              .toUtc()
              .toIso8601String(),
    );

/// Whether an export response holds no sessions (a CSV then has only its header row).
bool isEmptyExport(String data, String format) {
  if (data.trim().isEmpty) return true;
  if (format == 'csv') return const LineSplitter().convert(data.trim()).length < 2;
  final decoded = jsonDecode(data);
  return decoded is Map && decoded['session_count'] == 0;
}

class ExportWorkoutSheet extends ConsumerStatefulWidget {
  const ExportWorkoutSheet({super.key});

  @override
  ConsumerState<ExportWorkoutSheet> createState() => _ExportWorkoutSheetState();
}

class _ExportWorkoutSheetState extends ConsumerState<ExportWorkoutSheet> {
  DateTime? _startAt;
  DateTime? _endAt;
  String _format = 'json';
  bool _isLoading = false;
  String? _error;

  Future<void> _pickDate(bool isStart) async {
    final initialDate = isStart 
        ? (_startAt ?? DateTime.now().subtract(const Duration(days: 30))) 
        : (_endAt ?? DateTime.now());
        
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startAt = picked;
        } else {
          _endAt = picked;
        }
      });
    }
  }

  Future<void> _export() async {
    if (_startAt != null && _endAt != null && _endAt!.isBefore(_startAt!)) {
      setState(() => _error = 'End date cannot be before start date.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final range = exportRange(_startAt, _endAt);
      final data = await ref.read(historyRepositoryProvider).exportWorkouts(
        startAt: range.startAt,
        endAt: range.endAt,
        format: _format,
      );

      if (isEmptyExport(data, _format)) {
        if (mounted) {
          setState(() => _error = 'No workout data found for this range.');
        }
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/fitness-ai-workouts.$_format');
      await file.writeAsString(data);

      if (mounted) {
        final box = context.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path)],
            text: 'My Fitness AI workouts',
            sharePositionOrigin: box != null ? box.localToGlobal(Offset.zero) & box.size : null,
          ),
        );
        if (mounted) Navigator.pop(context);
      }
    } catch (e, st) {
      logError(e, st, context: 'Export failed');
      if (mounted) setState(() => _error = userMessage(e, action: 'export your workouts'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 24, right: 24, top: 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Text('Export Workouts', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text('Download your data to JSON or CSV.', style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _pickDate(true),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Start Date (Optional)',
                        prefixIcon: const Icon(Icons.date_range),
                        suffixIcon: _startAt != null 
                            ? IconButton(icon: const Icon(Icons.clear, size: 16), onPressed: () => setState(() => _startAt = null))
                            : null,
                      ),
                      child: Text(_startAt != null ? DateFormat('MMM d, yyyy').format(_startAt!) : 'Any'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _pickDate(false),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'End Date (Optional)',
                        prefixIcon: const Icon(Icons.date_range),
                        suffixIcon: _endAt != null 
                            ? IconButton(icon: const Icon(Icons.clear, size: 16), onPressed: () => setState(() => _endAt = null))
                            : null,
                      ),
                      child: Text(_endAt != null ? DateFormat('MMM d, yyyy').format(_endAt!) : 'Any'),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            Text('Format', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'json', label: Text('JSON'), icon: Icon(Icons.data_object)),
                ButtonSegment(value: 'csv', label: Text('CSV'), icon: Icon(Icons.table_chart)),
              ],
              selected: {_format},
              onSelectionChanged: (set) => setState(() => _format = set.first),
            ),
            
            const SizedBox(height: 32),
            if (_error case final message?) InlineError(message),
            FilledButton.icon(
              onPressed: _isLoading ? null : _export,
              icon: _isLoading ? SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: theme.colorScheme.onPrimary, strokeWidth: 2)) : const Icon(Icons.download),
              label: Text(_isLoading ? 'Exporting...' : 'Export & Share'),
              style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
