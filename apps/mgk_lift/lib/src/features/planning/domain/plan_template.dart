import '../../tracking/data/exercise_catalogue.dart';
import 'standing_plan.dart';
import 'training_split.dart';

/// Builds a whole plan from the intake, deterministically.
///
/// ## Roles first, movements second
///
/// A day is a list of **roles** — horizontal press, vertical pull, hinge — and
/// the movement is whichever thing best fills that role with the equipment
/// somebody has. That ordering is what makes the plan survive contact with a
/// real gym: no cable machine swaps the movement and leaves the role alone, so
/// "your horizontal press has stalled" still means something afterwards.
///
/// ## Why this is not a model's job
///
/// Third time the same principle: the load rule became a schema property, the
/// split became arithmetic on the day count, and the shape of a week is a
/// template. A generated plan can be checked ([StandingPlanRules]) but a
/// template cannot be wrong in the first place, and `surfaces.ts` is explicit
/// that anything the coach lays out in prose is a second version of somebody's
/// training that nobody checked.
///
/// What the coach is still for is everything a template cannot know: what to do
/// about a sore shoulder, whether this week was enough, and which movement to
/// put in a slot that has stopped paying.
///
/// ## Volume
///
/// Each day carries five or six movements, which at three or four hard sets
/// apiece and two exposures a week lands each muscle group inside the 12–20
/// weekly sets the evidence points at. Six is the ceiling on purpose: a
/// seven-movement session is the one people quietly start cutting short, and a
/// plan somebody abandons has no volume at all.
abstract final class PlanTemplate {
  /// The roles each day of a split is made of, in the order they are trained.
  ///
  /// Compounds first, throughout. The movement that most needs a fresh nervous
  /// system is the one worth doing first, and it is also the one whose numbers
  /// the plan is measured in.
  static const Map<String, List<({String role, bool main})>> _days = {
    // ---- Upper / Lower ----
    'Upper': <({String role, bool main})>[
      (role: 'horizontal press', main: true),
      (role: 'vertical pull', main: true),
      (role: 'vertical press', main: false),
      (role: 'horizontal row', main: false),
      (role: 'lateral raise', main: false),
      (role: 'triceps', main: false),
    ],
    'Lower': <({String role, bool main})>[
      (role: 'squat', main: true),
      (role: 'hinge', main: true),
      (role: 'quad accessory', main: false),
      (role: 'hamstring accessory', main: false),
      (role: 'calf', main: false),
    ],
    // ---- Push / Pull / Legs ----
    'Push': <({String role, bool main})>[
      (role: 'horizontal press', main: true),
      (role: 'vertical press', main: false),
      (role: 'incline press', main: false),
      (role: 'lateral raise', main: false),
      (role: 'triceps', main: false),
    ],
    'Pull': <({String role, bool main})>[
      (role: 'vertical pull', main: true),
      (role: 'horizontal row', main: false),
      (role: 'rear delt', main: false),
      (role: 'biceps', main: false),
    ],
    'Legs': <({String role, bool main})>[
      (role: 'squat', main: true),
      (role: 'hinge', main: true),
      (role: 'quad accessory', main: false),
      (role: 'hamstring accessory', main: false),
      (role: 'calf', main: false),
    ],
    // ---- Full body ----
    //
    // Three variants rather than one repeated, so a two- or three-day week
    // still rotates its main lift instead of squatting heavy every session.
    'Full body A': <({String role, bool main})>[
      (role: 'squat', main: true),
      (role: 'horizontal press', main: true),
      (role: 'horizontal row', main: false),
      (role: 'hamstring accessory', main: false),
      (role: 'calf', main: false),
    ],
    'Full body B': <({String role, bool main})>[
      (role: 'hinge', main: true),
      (role: 'vertical press', main: true),
      (role: 'vertical pull', main: false),
      (role: 'quad accessory', main: false),
      (role: 'lateral raise', main: false),
    ],
    'Full body C': <({String role, bool main})>[
      (role: 'squat', main: true),
      (role: 'incline press', main: true),
      (role: 'horizontal row', main: false),
      (role: 'triceps', main: false),
      (role: 'biceps', main: false),
    ],
  };

  /// What fills a role, best first.
  ///
  /// **Every name here exists in `exerciseCatalogue`.** Checked rather than
  /// written from memory: half of a first draft did not — no "Lat Pulldown", no
  /// "Romanian Deadlift", no "Standing Calf Raise" — and a plan naming a
  /// movement the catalogue does not have renders a placeholder thumbnail and
  /// breaks the swap, which reads as the app being broken rather than as a
  /// typo.
  static const Map<String, List<({String movement, Equipment needs})>>
  _fills = {
    'horizontal press': <({String movement, Equipment needs})>[
      (movement: 'Barbell Bench Press', needs: Equipment.fullGym),
      (movement: 'Dumbbell Bench Press', needs: Equipment.homeWeights),
      (movement: 'Push-up', needs: Equipment.bodyweight),
    ],
    'incline press': <({String movement, Equipment needs})>[
      (movement: 'Incline Dumbbell Press', needs: Equipment.homeWeights),
      (movement: 'Chest Dips', needs: Equipment.bodyweight),
    ],
    'vertical press': <({String movement, Equipment needs})>[
      (movement: 'Barbell Overhead Press', needs: Equipment.fullGym),
      (movement: 'Dumbbell Shoulder Press', needs: Equipment.homeWeights),
    ],
    'vertical pull': <({String movement, Equipment needs})>[
      (movement: 'Wide Grip Lat Pull Down', needs: Equipment.fullGym),
      (movement: 'Pull-up', needs: Equipment.bodyweight),
    ],
    'horizontal row': <({String movement, Equipment needs})>[
      (movement: 'Barbell Row', needs: Equipment.fullGym),
      (movement: 'Cable Row', needs: Equipment.fullGym),
      (movement: 'Dumbbell Row', needs: Equipment.homeWeights),
      (movement: 'Body Row', needs: Equipment.bodyweight),
    ],
    'lateral raise': <({String movement, Equipment needs})>[
      (movement: 'Dumbbell Lateral Raise', needs: Equipment.homeWeights),
    ],
    'rear delt': <({String movement, Equipment needs})>[
      (
        movement: 'Lying One Arm Rear Lateral Raise',
        needs: Equipment.homeWeights,
      ),
    ],
    'triceps': <({String movement, Equipment needs})>[
      (movement: 'Cable Tricep Pushdown', needs: Equipment.fullGym),
      (movement: 'Bench Dips', needs: Equipment.bodyweight),
    ],
    'biceps': <({String movement, Equipment needs})>[
      (
        movement: 'Alternating Bicep Curl With Dumbbell',
        needs: Equipment.homeWeights,
      ),
      (movement: 'Chin-up', needs: Equipment.bodyweight),
    ],
    'squat': <({String movement, Equipment needs})>[
      (movement: 'Barbell Back Squat', needs: Equipment.fullGym),
      (movement: 'Barbell Lunges', needs: Equipment.homeWeights),
    ],
    'hinge': <({String movement, Equipment needs})>[
      (movement: 'Barbell Deadlift', needs: Equipment.fullGym),
      (movement: 'Barbell Romanian Deadlift', needs: Equipment.fullGym),
      (movement: 'Dumbbell Romanian Deadlift', needs: Equipment.homeWeights),
      (movement: 'Hyperextensions', needs: Equipment.bodyweight),
    ],
    'quad accessory': <({String movement, Equipment needs})>[
      (movement: 'Leg Press', needs: Equipment.fullGym),
      (movement: 'Barbell Lunges', needs: Equipment.homeWeights),
    ],
    'hamstring accessory': <({String movement, Equipment needs})>[
      (movement: 'Leg Curl', needs: Equipment.fullGym),
      (movement: 'Dumbbell Romanian Deadlift', needs: Equipment.homeWeights),
      (movement: 'Hyperextensions', needs: Equipment.bodyweight),
    ],
    'calf': <({String movement, Equipment needs})>[
      (movement: 'Calf Raise Machine', needs: Equipment.fullGym),
      (
        movement: 'Rocking Standing Calf Raise With Barbell',
        needs: Equipment.homeWeights,
      ),
      (movement: 'Donkey Calf Raises', needs: Equipment.bodyweight),
    ],
  };

  /// What a movement gets when nobody who knows about programming has said:
  /// in the fallback plan, and for a coach's movement that arrived without a
  /// prescription.
  ///
  /// **Conservative, and not a recommendation.** It runs when a model was
  /// unavailable, failed checking twice or left the numbers out, so it should
  /// be unremarkable rather than clever: per c6-rep-ranges hypertrophy is
  /// available across a wide range, so a middling one costs nothing, and a
  /// main lift sits lower because strength is where the load genuinely
  /// matters.
  static int setsFor({required bool isMain}) => isMain ? 4 : 3;
  static int repsFor({required bool isMain}) => isMain ? 6 : 10;

  /// Builds every slot for a split.
  ///
  /// [avoid] is matched against the ROLE, not the movement — an intake that
  /// says "left shoulder on pressing" rules out overhead work whatever it is
  /// called this month, where matching movement names would rule out one
  /// barbell and leave the dumbbell version in.
  static Map<String, List<MovementSlot>> slotsFor({
    required TrainingSplit split,
    required int days,
    Equipment equipment = Equipment.fullGym,
    Set<String> avoid = const <String>{},
  }) {
    final out = <String, List<MovementSlot>>{};
    for (final day in split.weekFor(days).toSet()) {
      final roles = _days[day] ?? const <({String role, bool main})>[];
      final slots = <MovementSlot>[];
      for (final r in roles) {
        if (avoid.contains(r.role)) continue;
        final movement = _fill(r.role, equipment);
        if (movement == null) continue;
        slots.add(
          MovementSlot(
            id: '${day.toLowerCase().replaceAll(' ', '-')}-${r.role.replaceAll(' ', '-')}',
            role: r.role,
            movement: movement,
            isMain: r.main,
            sets: setsFor(isMain: r.main),
            reps: repsFor(isMain: r.main),
          ),
        );
      }
      out[day] = slots;
    }
    return out;
  }

  /// The best movement for a role that the equipment allows, or null when the
  /// role cannot be filled at all.
  ///
  /// **Dropping the slot is more honest than inventing one**, and the gaps are
  /// real: the 266-movement catalogue has no bodyweight squat, no pike push-up
  /// and no glute bridge, so a bodyweight-only lifter genuinely cannot be given
  /// a squat, a vertical press or a lateral raise from it. That is a catalogue
  /// problem rather than a planning one, and papering over it with a movement
  /// that does not exist would render a placeholder thumbnail and break the
  /// swap — see the note on [_fills].
  static String? _fill(String role, Equipment have) {
    for (final f in _fills[role] ?? const []) {
      if (have.canDo(f.needs)) return f.movement;
    }
    return null;
  }
}

/// What somebody has to train with, coarsest first.
enum Equipment {
  bodyweight,
  minimalKit,
  homeWeights,
  fullGym;

  /// Whether this kit covers a movement's requirement. Ordered, so a full gym
  /// can do everything a home setup can and a home setup everything bodyweight
  /// can — which is why the fill lists read best-first and stop at the first
  /// thing that fits.
  bool canDo(Equipment needs) => index >= needs.index;

  /// Which of the catalogue's `equipment` values this kit covers.
  ///
  /// The catalogue labels a movement with one thing it needs — Barbell, Cable,
  /// Machine, Bodyweight and so on — and this maps a lifter's answer onto that
  /// vocabulary so the coach is never offered a machine they do not have.
  ///
  /// **Bodyweight is in every set.** Somebody with a full gym can still do a
  /// press-up, and excluding it because they have better options would be the
  /// filter deciding what they want rather than what they can.
  Set<String> get catalogueEquipment => switch (this) {
    Equipment.fullGym => const <String>{
      'Barbell',
      'Dumbbell',
      'Cable',
      'Machine',
      'EZ Bar',
      'Bodyweight',
      'Band',
      'Stability Ball',
      'Balance Board',
      'Bike',
      'Treadmill',
      'Wall Ball',
    },
    Equipment.homeWeights => const <String>{
      'Barbell',
      'Dumbbell',
      'EZ Bar',
      'Bodyweight',
      'Band',
      'Stability Ball',
    },
    Equipment.minimalKit => const <String>{
      'Dumbbell',
      'Band',
      'Bodyweight',
      'Stability Ball',
    },
    Equipment.bodyweight => const <String>{'Bodyweight'},
  };

  /// What the coach extracted, in the lifter's words, read as a kit.
  ///
  /// **It is free text, not the option that was tapped.** The intake stores
  /// what the coach heard — "full gym", "dumbbells at home", "a rack in my
  /// garage" — and this used to match only the four option labels exactly,
  /// sending everything else, a declined answer included, to bodyweight. So a
  /// lifter who typed "commercial gym" was planned from press-ups.
  ///
  /// **Unknown reads as a full gym**, because the two mistakes are not the
  /// same size. A catalogue that is too wide offers a machine somebody lacks,
  /// and the swap sheet fixes that in one tap mid-session; one that is too
  /// narrow builds the whole week from the wrong movements. The coach is still
  /// given their own words beside the catalogue.
  static Equipment fromAnswer(String answer) {
    var a = answer.toLowerCase().trim();

    // "Nothing" and "none" are answers, and they mean no kit.
    if (RegExp(r'^(none|nothing|no kit|no equipment)\b').hasMatch(a)) {
      return Equipment.bodyweight;
    }
    // **What they do NOT have is struck out before anything is matched.** "No
    // gym, just dumbbells" contains "gym", and reading it as one built a week
    // of barbells and cables for somebody who said the opposite.
    final without = RegExp(
      r"\b(no|not|without|don'?t have|do not have)( an?| any)? "
      r'(gym|machines?|barbells?|racks?|cables?)\b',
    );
    final noGym = without.allMatches(a).any((m) => m.group(3) == 'gym');
    a = a.replaceAll(without, ' ');
    bool has(List<String> words) => words.any(a.contains);

    // The option labels first, so a tapped answer is never reinterpreted.
    switch (a) {
      case 'a full gym':
        return Equipment.fullGym;
      case 'home, with weights':
        return Equipment.homeWeights;
      case 'minimal kit':
        return Equipment.minimalKit;
      case 'bodyweight only':
        return Equipment.bodyweight;
    }
    if (has(const <String>[
      'bodyweight',
      'body weight',
      'no equipment',
      'no kit',
      'calisthenics',
    ])) {
      return Equipment.bodyweight;
    }
    // Before "gym": a home gym is a home setup, whatever it is called.
    if (has(const <String>['home', 'garage'])) return Equipment.homeWeights;
    if (has(const <String>['gym', 'barbell', 'rack', 'machine', 'cable'])) {
      return Equipment.fullGym;
    }
    if (has(const <String>['minimal', 'band', 'kettlebell', 'dumbbell'])) {
      return Equipment.minimalKit;
    }
    // "No gym" and nothing else named: the kit they have is themselves.
    return noGym ? Equipment.bodyweight : Equipment.fullGym;
  }
}

/// The movement names a lifter can actually use, for the coach to choose from.
///
/// **Names only, and filtered.** The whole catalogue is 266 entries with muscle
/// groups and equipment attached; the coach needs the names it may write and
/// nothing else, and sending the ones this person cannot do is both a longer
/// prompt and an invitation to prescribe a cable machine to somebody with a
/// pair of dumbbells.
List<String> catalogueFor(Equipment equipment) {
  final allowed = equipment.catalogueEquipment;
  return <String>[
    for (final e in exerciseCatalogue)
      if (allowed.contains(e.equipment)) e.name,
  ]..sort();
}
