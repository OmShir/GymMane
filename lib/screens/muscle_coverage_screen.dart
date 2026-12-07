import 'package:flutter/material.dart';

import '../catalog/exercise_catalog.dart';
import '../l10n/l10n.dart';
import '../models/exercise.dart';
import '../state/fit_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/body_map.dart';
import '../widgets/glass.dart';

class MuscleCoverageScreen extends StatelessWidget {
  const MuscleCoverageScreen({super.key});

  static const Map<String, double> _targets = {
    'chest': 8, 'back': 8, 'shoulders': 8, 'quads': 8,
    'hamstrings': 8, 'glutes': 6, 'biceps': 4, 'triceps': 4,
    'forearm': 4, 'trapezius': 4, 'lowerback': 4, 'calves': 4,
    'abdomen': 4, 'obliques': 4,
  };

  Map<String, double> _weeklyCoverage() {
    final out = <String, double>{};
    final frequency = <String, int>{};
    var scheduled = false;
    if (fit.rotating) {
      for (final r in fit.rotationRoutines) {
        frequency[r.id] = 1;
      }
      scheduled = frequency.isNotEmpty;
    } else {
      for (var day = 1; day <= 7; day++) {
        for (final id in fit.planIdsOn(day)) {
          frequency[id] = (frequency[id] ?? 0) + 1;
          scheduled = true;
        }
      }
    }
    if (!scheduled) {
      for (final r in fit.activeRoutines) {
        frequency[r.id] = 1;
      }
    }
    for (final entry in frequency.entries) {
      final routine = fit.routineById(entry.key);
      if (routine == null || routine.archived) continue;
      for (final item in fit.routineSlots(routine)) {
        final sets = fit.routineSets(routine, item.slot) * entry.value;
        out[item.ex.primary] = (out[item.ex.primary] ?? 0) + sets;
        for (final muscle in item.ex.secondary) {
          out[muscle] = (out[muscle] ?? 0) + sets * 0.5;
        }
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final gc = context.gc;
    final coverage = _weeklyCoverage();
    final muscles = [...kMuscles]..sort((a, b) => (coverage[a.id] ?? 0).compareTo(coverage[b.id] ?? 0));
    final missing = muscles.where((m) => (coverage[m.id] ?? 0) <= 0).toList();
    final low = muscles.where((m) {
      final v = coverage[m.id] ?? 0;
      return v > 0 && v < (_targets[m.id] ?? 6) * 0.5;
    }).toList();
    final included = {
      for (final r in fit.activeRoutines)
        for (final slot in fit.routineSlots(r)) slot.ex.id,
    };
    final gaps = [...missing, ...low];
    final hasSchedule = fit.rotating || List.generate(7, (i) => i + 1).any((d) => fit.planIdsOn(d).isNotEmpty);

    return Scaffold(
      backgroundColor: gc.bg,
      appBar: AppBar(
        backgroundColor: gc.bg,
        elevation: 0,
        title: Text('Muscle coverage analysis', style: AppTheme.f(19, weight: FontWeight.w800, color: gc.text)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
        children: [
          SoftCard(
            radius: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Planned weekly muscle coverage', style: AppTheme.f(15, weight: FontWeight.w800, color: gc.text)),
                const SizedBox(height: 6),
                Text(
                  fit.rotating
                      ? 'Estimated from the active rotation. Each routine is counted once per cycle.'
                      : hasSchedule
                          ? 'Estimated from the routines assigned to each weekday.'
                          : 'No weekly schedule found. Each active routine is counted once; assign routines to weekdays for a weekly estimate.',
                  style: AppTheme.s(12, color: gc.textSecondary),
                ),
                const SizedBox(height: 16),
                BodyHeatMap(
                  intensity: {
                    for (final m in kMuscles)
                      m.id: ((coverage[m.id] ?? 0) / (_targets[m.id] ?? 6)).clamp(0.0, 1.0),
                  },
                ),
                const SizedBox(height: 12),
                Row(children: [
                  _legendDot(gc.bgRaised2, 'None', gc),
                  const SizedBox(width: 14),
                  _legendDot(gc.warn, 'Partial', gc),
                  const SizedBox(width: 14),
                  _legendDot(heatRamp(gc, fit.heatTone).last, 'Near target', gc),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _metric(gc, missing.length.toString(), 'Not trained')),
            const SizedBox(width: 10),
            Expanded(child: _metric(gc, low.length.toString(), 'Low coverage')),
            const SizedBox(width: 10),
            Expanded(child: _metric(gc, kMuscles.length.toString(), 'Muscle groups')),
          ]),
          const SizedBox(height: 18),
          Text('Coverage by muscle', style: AppTheme.f(17, weight: FontWeight.w800, color: gc.text)),
          const SizedBox(height: 8),
          SoftCard(
            radius: 20,
            child: Column(children: [
              for (final muscle in muscles)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    Expanded(child: Text(t.muscle(muscle.id), style: AppTheme.s(13, weight: FontWeight.w600, color: gc.text))),
                    SizedBox(
                      width: 92,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: LinearProgressIndicator(
                          minHeight: 6,
                          value: ((coverage[muscle.id] ?? 0) / (_targets[muscle.id] ?? 6)).clamp(0.0, 1.0),
                          backgroundColor: gc.bgRaised2,
                          color: (coverage[muscle.id] ?? 0) <= 0
                              ? gc.danger
                              : (coverage[muscle.id] ?? 0) < (_targets[muscle.id] ?? 6) * 0.5
                                  ? gc.warn
                                  : gc.sage,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 58,
                      child: Text(
                        (coverage[muscle.id] ?? 0).toStringAsFixed(1) + ' / ' + (_targets[muscle.id] ?? 6).toStringAsFixed(0),
                        textAlign: TextAlign.end,
                        style: AppTheme.s(11, weight: FontWeight.w700, color: gc.textSecondary),
                      ),
                    ),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 18),
          Text('Suggested exercises to address gaps', style: AppTheme.f(17, weight: FontWeight.w800, color: gc.text)),
          const SizedBox(height: 6),
          Text('Suggestions target muscles with zero or low planned coverage. Add them only if recovery and total workload allow.',
              style: AppTheme.s(12, color: gc.textSecondary)),
          const SizedBox(height: 10),
          if (gaps.isEmpty)
            SoftCard(radius: 18, child: Text('No major coverage gaps detected by this screening rule.', style: AppTheme.s(13, color: gc.textSecondary)))
          else
            for (final muscle in gaps.take(6)) ...[
              _recommendationCard(gc, muscle, included),
              const SizedBox(height: 9),
            ],
          const SizedBox(height: 10),
          Text('Method and limitations', style: AppTheme.f(15, weight: FontWeight.w800, color: gc.text)),
          const SizedBox(height: 6),
          Text(
            'Primary-muscle sets count as 1.0; each listed secondary muscle counts as 0.5. Reference targets are screening thresholds, not universal prescriptions. Exercise labels and muscle mappings come from the app catalog. This screen analyzes planned exposure, not actual muscle strength, hypertrophy, technique, effort, or recovery.',
            style: AppTheme.s(12, color: gc.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _recommendationCard(GymColors gc, Muscle muscle, Set<String> included) {
    final candidates = kExercises.where((e) => e.primary == muscle.id && !included.contains(e.id)).take(2).toList();
    return SoftCard(
      radius: 18,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t.muscle(muscle.id), style: AppTheme.f(14, weight: FontWeight.w800, color: gc.text)),
        const SizedBox(height: 4),
        Text('Suggested addition: 2 sets per week to start', style: AppTheme.s(11, color: gc.textSecondary)),
        if (candidates.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('No unused primary-target exercise found in the built-in catalog.', style: AppTheme.s(12, color: gc.textSecondary)),
          )
        else
          for (final exercise in candidates)
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Row(children: [
                Expanded(child: Text(exerciseName(exercise), style: AppTheme.s(13, weight: FontWeight.w600, color: gc.text))),
                Text(exercise.equipment, style: AppTheme.s(11, color: gc.textTertiary)),
              ]),
            ),
      ]),
    );
  }

  Widget _metric(GymColors gc, String value, String label) => SoftCard(
        radius: 16,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: AppTheme.f(22, weight: FontWeight.w800, color: gc.text)),
          const SizedBox(height: 3),
          Text(label, style: AppTheme.s(10, color: gc.textSecondary)),
        ]),
      );

  Widget _legendDot(Color color, String label, GymColors gc) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: AppTheme.s(10, color: gc.textSecondary)),
      ]);
}
