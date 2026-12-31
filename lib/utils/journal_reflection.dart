/// Feedback on a journal entry made on the device, for when no AI is set up or
/// it can't be reached. It looks for words in the text, so it is simpler than
/// an AI answer, but it is free, works offline and keeps the entry private.
library;

const _positive = {
  'accomplished', 'amazing', 'awesome', 'better', 'calm', 'confident', //
  'enjoyed', 'excited', 'fun', 'glad', 'good', 'grateful', 'great', 'happy',
  'hopeful', 'love', 'loved', 'motivated', 'peaceful', 'productive', 'proud',
  'relaxed', 'relieved', 'thankful', 'well', 'wonderful',
};

const _negative = {
  'afraid', 'alone', 'angry', 'annoyed', 'anxious', 'awful', 'bad', //
  'burnout', 'cried', 'depressed', 'difficult', 'disappointed', 'drained',
  'exhausted', 'failed', 'frustrated', 'guilty', 'hopeless', 'hurt', 'lonely',
  'lost', 'nervous', 'overwhelmed', 'panic', 'sad', 'scared', 'stressed',
  'stressful', 'struggling', 'stuck', 'terrible', 'tired', 'unmotivated',
  'upset', 'worried', 'worse', 'worst',
};

const _negations = {
  'not', 'never', 'no', 'isnt', 'wasnt', 'dont', 'didnt', 'cant', //
  'couldnt', 'hardly', 'without',
};

/// Phrases that need a person, not a planner
final _crisis = RegExp(
    r'\b(suicide|suicidal|kill(ing)? myself|end(ing)? my life|want to die|'
    r'wanna die|self[ -]?harm(ing)?|hurt(ing)? myself|cut(ting)? myself|'
    r"don'?t want to (live|be alive))\b");

/// What an entry can be about, the most pressing first, with a step for each
const _topics = [
  (
    words: {
      'overwhelmed', 'stress', 'stressed', 'stressful', 'pressure', //
      'panic', 'anxious', 'worried', 'nervous', 'burnout',
    },
    step: 'Write down everything on your mind, then pick just one thing to do '
        'first.',
  ),
  (
    words: {
      'tired', 'exhausted', 'sleep', 'slept', 'sleepy', 'insomnia', //
      'drained', 'burnout',
    },
    step: 'Go to bed 30 minutes earlier tonight and leave your phone out of '
        'reach.',
  ),
  (
    words: {
      'exam', 'exams', 'quiz', 'test', 'study', 'studying', 'studied', //
      'assignment', 'assignments', 'homework', 'lecture', 'class', 'readings',
      'revision',
    },
    step: 'Plan one 25-minute study session for tomorrow and choose the topic '
        'now.',
  ),
  (
    words: {
      'procrastinate', 'procrastinated', 'procrastinating', 'lazy', //
      'distracted', 'unmotivated', 'stuck', 'postponed', 'delayed',
    },
    step: 'Start the task you are avoiding for only five minutes, then decide '
        'whether to go on.',
  ),
  (
    words: {
      'work', 'job', 'boss', 'meeting', 'deadline', 'deadlines', //
      'project', 'presentation', 'client',
    },
    step: 'Choose the one work task that matters most tomorrow and do it '
        'first.',
  ),
  (
    words: {
      'argued', 'argument', 'fight', 'fought', 'lonely', 'alone', //
      'friend', 'friends', 'family', 'mom', 'mum', 'dad', 'sister', 'brother',
    },
    step: 'Send a short message to someone you care about today.',
  ),
  (
    words: {
      'gym', 'walk', 'walked', 'run', 'exercise', 'workout', 'sick', //
      'headache', 'health', 'food', 'eating',
    },
    step: 'Take a 15-minute walk or stretch, and drink some water.',
  ),
];

/// Steps that fit any entry with that mood, for when the topics give too few
const _general = {
  'Positive': [
    'Write down what made today go well so you can repeat it.',
    'Use this energy for one task you have been putting off.',
    'Share your good news with someone.',
  ],
  'Negative': [
    'Take five slow breaths and a short break before your next task.',
    'Pick one small thing you can finish today.',
    'Do one thing you enjoy this evening, even for ten minutes.',
  ],
  'Mixed': [
    'Name one thing that went well and one you would change.',
    'Pick one small thing you can finish today.',
    'Leave some free time tomorrow to recover.',
  ],
  'Neutral': [
    'Choose your top task for tomorrow.',
    'Note one thing you are grateful for today.',
    'Set aside ten minutes for something you enjoy.',
  ],
};

const _feedback = {
  'Positive': 'It sounds like there was a lot to feel good about here. Take a '
      'moment to enjoy it, you earned it.',
  'Negative': 'That sounds like a lot to carry. Writing it down is a good '
      'first step, and you don\'t have to fix everything at once.',
  'Mixed': 'There were hard parts here and good ones too. Both count, and '
      'noticing them will help you plan the next days.',
  'Neutral': 'Thank you for taking a moment to write. Small notes like this '
      'make it easier to see patterns over time.',
};

/// Returns 'mood', 'feedback' and three 'actionableSteps' for [text], the same
/// shape as the AI answer.
Map<String, dynamic> reflectOnJournal(String text) {
  final lower = text.toLowerCase().replaceAll('’', "'");
  if (_crisis.hasMatch(lower)) {
    return {
      'mood': 'Negative',
      'feedback': 'I\'m really sorry you\'re feeling this way. You deserve '
          'support from a person right now, not only a planner.',
      'actionableSteps': [
        'If you might be in danger, call your local emergency number now.',
        'Contact a crisis helpline or a doctor and tell them what you wrote.',
        'Tell someone you trust how you feel and ask them to stay with you.',
      ],
    };
  }

  final words = RegExp(r'[a-z]+')
      .allMatches(lower.replaceAll("'", ''))
      .map((m) => m[0]!)
      .toList();
  var good = false, bad = false;
  for (var i = 0; i < words.length; i++) {
    final positive = _positive.contains(words[i]);
    if (!positive && !_negative.contains(words[i])) continue;
    // "not happy" and "not very happy" turn the word around
    final negated =
        words.sublist(i < 2 ? 0 : i - 2, i).any(_negations.contains);
    if (positive != negated) {
      good = true;
    } else {
      bad = true;
    }
  }
  final mood = good && bad
      ? 'Mixed'
      : good
          ? 'Positive'
          : bad
              ? 'Negative'
              : 'Neutral';

  // At most two by topic, so one step always answers the mood.
  final steps = [
    ..._topics
        .where((topic) => words.any(topic.words.contains))
        .map((topic) => topic.step)
        .take(2),
    ..._general[mood]!,
  ].take(3).toList();
  return {
    'mood': mood,
    'feedback': _feedback[mood]!,
    'actionableSteps': steps,
  };
}
