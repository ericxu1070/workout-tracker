/// The voices the stretch coach can speak in: two recorded ElevenLabs voices,
/// or the phone's own text-to-speech (ADR 69).
enum CoachVoice {
  brian('Brian'),
  lily('Lily'),
  phone('Phone voice');

  const CoachVoice(this.label);

  final String label;

  static CoachVoice of(String name) =>
      values.firstWhere((v) => v.name == name, orElse: () => brian);
}

/// Every phrase the coach says, each with the text a recorded voice speaks
/// for it. `tool/coach_lines.dart` hands this to `tools/render_coach_voice.py`.
const coachLines = <String, String>{
  'Start': 'Start.',
  'Switch': 'Switch.',
  '3': 'Three.',
  '2': 'Two.',
  '1': 'One.',
  'Pigeon pose': 'Pigeon pose.',
  'Butterfly stretch': 'Butterfly stretch.',
  'Lizard lunge': 'Lizard lunge.',
  'Standing forward fold': 'Standing forward fold.',
  'Seated single-leg stretch': 'Seated single-leg stretch.',
  'Downward-facing dog': 'Downward-facing dog.',
  'Standing quad stretch': 'Standing quad stretch.',
  'Kneeling couch stretch': 'Kneeling couch stretch.',
  'Kneeling quad lean': 'Kneeling quad lean.',
  'Wall calf stretch': 'Wall calf stretch.',
  'Stair heel drop': 'Stair heel drop.',
  'Kneeling ankle dorsiflexion': 'Kneeling ankle dorsiflexion.',
  'Plantar ankle sit': 'Plantar ankle sit.',
  'Thread the needle': 'Thread the needle.',
  'Cat pose stretch': 'Cat pose stretch.',
  'Eagle arms stretch': 'Eagle arms stretch.',
  'Doorway chest stretch': 'Doorway chest stretch.',
  'Behind-back chest opener': 'Behind-back chest opener.',
  'Cross-body shoulder stretch': 'Cross-body shoulder stretch.',
  'Overhead triceps & shoulder': 'Overhead triceps and shoulder.',
  'Sleeper shoulder stretch': 'Sleeper shoulder stretch.',
  'Child\'s pose lat reach': 'Child\'s pose lat reach.',
  'Standing side bend': 'Standing side bend.',
  'Supine spinal twist': 'Supine spinal twist.',
  'Cobra pose': 'Cobra pose.',
  'Seated spinal twist': 'Seated spinal twist.',
  'Legs up the wall': 'Legs up the wall.',
  'Shoulder backbend': 'Shoulder backbend.',
  'Spine backbend': 'Spine backbend.',
  'Rear hand clasp': 'Rear hand clasp.',
  'Wrist-biceps stretch': 'Wrist-biceps stretch.',
  'One-leg pike': 'One-leg pike.',
  'Kneeling lunge': 'Kneeling lunge.',
  'Pancake': 'Pancake.',
  'Sun salutation A': 'Sun salutation "A".',
  'Foam roll upper back': 'Foam roll upper back.',
  'Foam roll rear shoulder': 'Foam roll rear shoulder.',
  'Shoulder capsule stretch': 'Shoulder capsule stretch.',
  'Band pec stretch': 'Band pec stretch.',
  'Rack lat stretch': 'Rack lat stretch.',
  'Band dislocations': 'Band dislocations.',
  'IT band foam roll': 'I.T. band foam roll.',
  'Adductor foam roll': 'Adductor foam roll.',
  'Glute ball roll': 'Glute ball roll.',
  'Bent-knee iron cross': 'Bent-knee iron cross.',
  'Roll-over into V-sit': 'Rollover into V sit.',
  'Rocking frog': 'Rocking frog.',
  'Fire hydrant circles': 'Fire hydrant circles.',
  'Mountain climbers': 'Mountain climbers.',
  'Cossack squats': 'Cossack squats.',
  'Seated piriformis stretch': 'Seated piriformis stretch.',
  'Elevated hip flexor stretch': 'Elevated hip flexor stretch.',
};

/// The file name a phrase's clip has under `assets/voice/<voice>/`.
String clipSlug(String words) => words
    .toLowerCase()
    .replaceAll("'", '')
    .replaceAll(RegExp('[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-|-$'), '');

/// The clip asset for [words] in [voice]; null when the phone speaks them.
String? clipOf(CoachVoice voice, String words) =>
    voice == CoachVoice.phone || !coachLines.containsKey(words)
    ? null
    : 'assets/voice/${voice.name}/${clipSlug(words)}.ogg';
