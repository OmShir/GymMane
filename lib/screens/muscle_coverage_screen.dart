import 'package:flutter/material.dart';

import '../catalog/exercise_catalog.dart';
import '../l10n/l10n.dart';
import '../models/exercise.dart';
import '../models/workout.dart';
import '../state/fit_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/body_map.dart';
import '../widgets/ui_kit.dart';

class MuscleCoverageScreen extends StatelessWidget {
  const MuscleCoverageScreen({super.key});

  static const Map<String, double> _targets = {
    'chest': 8, 'back': 8, 'shoulders': 8, 'quads': 8,
    'hamstrings': 8, 'glutes': 6, 'biceps': 4, 'triceps': 4,
    'forearm': 4, 'trapezius': 4, 'lowerback': 4, 'calves': 4,
    'abdomen': 4, 'obliques': 4,
  };

  String _s(String en, String fa) => appLanguage == 'fa' ? fa : en;

  int _workingSets(Routine routine, String slot) {
    final planned = routine.plan[slot];
    if (planned != null && planned.isNotEmpty) {
      return planned.where((set) => set.kind != SetKind.warmup).length;
    }
    return fit.routineSets(routine, slot);
  }

  Map<String, double> _completedCoverage28d() {
    final out = <String, double>{};
    final start = DateTime.now().subtract(const Duration(days: 28));
    for (final session in fit.sessions) {
      if (session.day.isBefore(start) || session.day.isAfter(DateTime.now())) continue;
      for (final exercise in session.exercises) {
        if (!fit.countsForMuscles(exercise.id)) continue;
        final sets = exercise.workingSets.length;
        if (sets <= 0) continue;
        // LoggedExercise stores the primary muscle at the time of logging.
        // Count only that directly recorded attribution; do not infer
        // secondary-muscle work from incomplete historical metadata.
        out[exercise.primary] = (out[exercise.primary] ?? 0) + sets;
      }
    }
    return out;
  }

  Map<String, double> _weeklyCoverage() {
    final out = <String, double>{};
    final frequency = <String, int>{};
    var scheduled = false;
    if (fit.rotating) {
      // Count every occurrence in the ordered cycle, including intentional
      // repeats of the same routine. Rest markers do not add training volume.
      for (final step in fit.rotationSteps) {
        if (step.startsWith('rest-')) continue;
        final id = step.contains('#') ? step.substring(0, step.lastIndexOf('#')) : step;
        frequency[id] = (frequency[id] ?? 0) + 1;
        scheduled = true;
      }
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
        if (!fit.countsForMuscles(item.ex.id)) continue;
        final sets = _workingSets(routine, item.slot) * entry.value;
        if (sets <= 0) continue;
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
    final completed = _completedCoverage28d();
    final completedMuscles = [...kMuscles]..sort((a, b) => (completed[b.id] ?? 0).compareTo(completed[a.id] ?? 0));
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
        title: Text(_s('Muscle coverage analysis', 'تحلیل پوشش عضلات'), style: AppTheme.f(19, weight: FontWeight.w800, color: gc.text)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
        children: [
          SoftCard(
            radius: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_s('Planned muscle coverage', 'پوشش عضلات در برنامه'), style: AppTheme.f(15, weight: FontWeight.w800, color: gc.text)),
                const SizedBox(height: 6),
                Text(
                  fit.rotating
                      ? _s('Estimated from the active rotation cycle, including repeated routine steps.', 'بر اساس چرخه فعال تمرین محاسبه شده و تکرار روتین‌ها نیز لحاظ شده است.')
                      : hasSchedule
                          ? _s('Estimated from routines assigned to each weekday.', 'بر اساس روتین‌های اختصاص‌یافته به روزهای هفته محاسبه شده است.')
                          : _s('No weekly schedule found. Each active routine is counted once; assign routines to weekdays for a weekly estimate.', 'برنامه هفتگی ثبت نشده است. هر روتین فعال یک‌بار محاسبه شده؛ برای برآورد هفتگی، روتین‌ها را به روزهای هفته اختصاص بده.'),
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
                  _legendDot(idleMuscle(gc), _s('None', 'بدون تمرین'), gc),
                  const SizedBox(width: 14),
                  _legendDot(heatColor(gc, 0.25), _s('Low', 'کم'), gc),
                  const SizedBox(width: 14),
                  _legendDot(heatColor(gc, 0.75), _s('Higher coverage', 'پوشش بیشتر'), gc),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _metric(gc, missing.length.toString(), _s('Not trained', 'بدون پوشش'))),
            const SizedBox(width: 10),
            Expanded(child: _metric(gc, low.length.toString(), _s('Low coverage', 'پوشش کم'))),
            const SizedBox(width: 10),
            Expanded(child: _metric(gc, kMuscles.length.toString(), _s('Muscle groups', 'گروه عضلانی'))),
          ]),
          const SizedBox(height: 18),
          Text(_s('Completed training · last 28 days', 'تمرین ثبت‌شده · ۲۸ روز گذشته'), style: AppTheme.f(17, weight: FontWeight.w800, color: gc.text)),
          const SizedBox(height: 6),
          Text(
            _s('Based on completed workout logs and their recorded primary-muscle labels. Secondary-muscle contribution is intentionally excluded here.', 'بر اساس جلسات ثبت‌شده و عضله اصلی ذخیره‌شده برای هر حرکت. سهم عضلات ثانویه در این بخش عمداً محاسبه نشده است.'),
            style: AppTheme.s(12, color: gc.textSecondary),
          ),
          const SizedBox(height: 8),
          SoftCard(
            radius: 20,
            child: Column(children: [
              for (final muscle in completedMuscles)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(children: [
                    Expanded(child: Text(t.muscle(muscle.id), style: AppTheme.s(12, weight: FontWeight.w600, color: gc.text))),
                    SizedBox(
                      width: 92,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: LinearProgressIndicator(
                          minHeight: 6,
                          value: ((completed[muscle.id] ?? 0) / 12).clamp(0.0, 1.0),
                          backgroundColor: gc.bgRaised2,
                          color: (completed[muscle.id] ?? 0) <= 0 ? gc.danger : gc.sage,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 38,
                      child: Text(
                        (completed[muscle.id] ?? 0).toStringAsFixed(0),
                        textAlign: TextAlign.end,
                        style: AppTheme.s(11, weight: FontWeight.w700, color: gc.textSecondary),
                      ),
                    ),
                  ]),
                ),
              if (completed.values.fold<double>(0, (a, b) => a + b) == 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_s('No completed working sets found in this period.', 'در این بازه ست تمرینی ثبت‌شده‌ای پیدا نشد.'), style: AppTheme.s(12, color: gc.textSecondary)),
                ),
            ]),
          ),
          const SizedBox(height: 18),
          Text(_s('Coverage by muscle', 'میزان پوشش هر عضله'), style: AppTheme.f(17, weight: FontWeight.w800, color: gc.text)),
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
          Text(_s('Suggested exercises to address gaps', 'حرکات پیشنهادی برای جبران کمبودها'), style: AppTheme.f(17, weight: FontWeight.w800, color: gc.text)),
          const SizedBox(height: 6),
          Text(_s('Suggestions target muscles with zero or low planned coverage. Add them only if recovery and total workload allow.', 'این حرکات برای عضلات بدون پوشش یا کم‌تمرین پیشنهاد شده‌اند. اضافه‌کردن آن‌ها باید با ظرفیت ریکاوری و حجم کل تمرین هماهنگ باشد.'),
              style: AppTheme.s(12, color: gc.textSecondary)),
          const SizedBox(height: 10),
          if (gaps.isEmpty)
            SoftCard(radius: 18, child: Text(_s('No major coverage gaps detected by this screening rule.', 'بر اساس معیار غربالگری فعلی، کمبود عمده‌ای در پوشش عضلات دیده نشد.'), style: AppTheme.s(13, color: gc.textSecondary)))
          else
            for (final muscle in gaps.take(6)) ...[
              _recommendationCard(gc, muscle, included),
              const SizedBox(height: 9),
            ],
          const SizedBox(height: 10),
          Text(_s('Method and limitations', 'روش محاسبه و محدودیت‌ها'), style: AppTheme.f(15, weight: FontWeight.w800, color: gc.text)),
          const SizedBox(height: 6),
          Text(
            _s(
              'Primary-muscle sets count as 1.0; each listed secondary muscle counts as 0.5. Reference thresholds are screening rules, not universal prescriptions. This screen analyzes planned exposure, not actual strength, hypertrophy, technique, effort, or recovery.',
              'ست عضله اصلی با ضریب ۱ و هر عضله ثانویه با ضریب ۰٫۵ محاسبه می‌شود. آستانه‌ها صرفاً معیار غربالگری هستند، نه نسخه تمرینی عمومی. این تحلیل میزان تمرین برنامه‌ریزی‌شده را می‌سنجد و قدرت واقعی، رشد عضله، تکنیک، شدت تلاش یا ریکاوری را اندازه‌گیری نمی‌کند.',
            ),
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
        Text(_s('Suggested addition: start with 2 sets per cycle', 'پیشنهاد اولیه: ۲ ست در هر چرخه'), style: AppTheme.s(11, color: gc.textSecondary)),
        if (candidates.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_s('No unused primary-target exercise found in the built-in catalog.', 'حرکت استفاده‌نشده‌ای با هدف‌گیری مستقیم این عضله در بانک حرکات پیدا نشد.'), style: AppTheme.s(12, color: gc.textSecondary)),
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
