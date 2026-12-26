import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/errors/error_log.dart';
import '../../../core/errors/error_messages.dart';
import '../../../core/errors/inline_error.dart';
import '../../../theme/app_theme.dart';
import '../application/calendar_provider.dart';
import '../data/calendar_repository.dart';

class CreateEventSheet extends ConsumerStatefulWidget {
  const CreateEventSheet({super.key});

  @override
  ConsumerState<CreateEventSheet> createState() => _CreateEventSheetState();
}

class _CreateEventSheetState extends ConsumerState<CreateEventSheet> {
  final _titleController = TextEditingController();
  final _locationController = TextEditingController();
  final _durationController = TextEditingController(text: '60');
  final _descriptionController = TextEditingController();

  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = TimeOfDay.now();
  String _selectedType = 'strength'; // Allowed: strength, cardio, flexibility, mixed
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    _durationController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 7)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _selectedTime.hour,
          _selectedTime.minute,
        );
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null) {
      setState(() {
        _selectedTime = picked;
        _selectedDate = DateTime(
          _selectedDate.year,
          _selectedDate.month,
          _selectedDate.day,
          picked.hour,
          picked.minute,
        );
      });
    }
  }

  Future<void> _saveEvent() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Please enter a workout title');
      return;
    }

    final durationMins = int.tryParse(_durationController.text.trim());
    if (durationMins == null || durationMins < 1 || durationMins > 600) {
      setState(() => _error = 'Enter a duration from 1 to 600 minutes.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final startDateTime = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

      final endDateTime = startDateTime.add(Duration(minutes: durationMins));

      // ISO 8601 string in UTC format with Z suffix (canonical backend specification)
      final startIso = startDateTime.toUtc().toIso8601String();
      final endIso = endDateTime.toUtc().toIso8601String();

      final canonicalEvent = <String, dynamic>{
        'title': title,
        'start': startIso,
        'end': endIso,
        'description': _descriptionController.text.trim(),
        'location': _locationController.text.trim(),
        'type': _selectedType, // 'strength', 'cardio', 'flexibility', 'mixed'
        'estimated_duration_min': durationMins,
      };

      await ref.read(calendarRepositoryProvider).createEvent(canonicalEvent);
      ref.invalidate(calendarEventsProvider);

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Workout Scheduled Successfully!'),
            backgroundColor: AppTheme.successEmerald,
          ),
        );
      }
    } catch (e, st) {
      logError(e, st, context: 'Scheduling a workout failed');
      if (mounted) {
        setState(
          () => _error = userMessage(
            e,
            action: 'schedule this workout',
            unconfirmed: 'Couldn\'t confirm this was saved. Check your calendar before trying again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateStr = DateFormat('MMM d, yyyy').format(_selectedDate);
    final timeStr = _selectedTime.format(context);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 20,
        right: 20,
        top: 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Schedule Workout',
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),

            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Workout Title',
                hintText: 'e.g. Heavy Leg Day',
                prefixIcon: Icon(Icons.fitness_center),
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Workout Type', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: _selectedType,
                        decoration: const InputDecoration(
                          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'strength', child: Text('Strength')),
                          DropdownMenuItem(value: 'cardio', child: Text('Cardio')),
                          DropdownMenuItem(value: 'flexibility', child: Text('Flexibility')),
                          DropdownMenuItem(value: 'mixed', child: Text('Mixed / Other')),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _selectedType = val);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: _pickDate,
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'Date', prefixIcon: Icon(Icons.calendar_today)),
                      child: Text(dateStr),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: InkWell(
                    onTap: _pickTime,
                    child: InputDecorator(
                      decoration: const InputDecoration(labelText: 'Time', prefixIcon: Icon(Icons.access_time)),
                      child: Text(timeStr),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _locationController,
                    decoration: const InputDecoration(
                      labelText: 'Location (Optional)',
                      hintText: 'e.g. ET GYM',
                      prefixIcon: Icon(Icons.location_on),
                    ),
                    textInputAction: TextInputAction.next,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 1,
                  child: TextField(
                    controller: _durationController,
                    decoration: const InputDecoration(
                      labelText: 'Duration',
                      suffixText: 'min',
                    ),
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            TextField(
              controller: _descriptionController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Notes / Warmup Details (Optional)',
                prefixIcon: Icon(Icons.notes),
              ),
            ),

            const SizedBox(height: 28),
            if (_error case final message?) InlineError(message),
            FilledButton(
              onPressed: _isLoading ? null : _saveEvent,
              style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
              child: _isLoading
                  ? SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: theme.colorScheme.onPrimary,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text('Schedule Event'),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
