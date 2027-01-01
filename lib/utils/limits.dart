/// The longest texts the app saves. firestore.rules refuses anything a little
/// longer than these, so change both together.
library;

const maxJournalLength = 50000;
const maxTaskTitleLength = 200;
const maxTaskDescriptionLength = 10000;
const maxSubtasks = 100;
const maxCategoryNameLength = 60;

/// Journal and task text beyond this is not sent to the AI.
const maxAiTextLength = 8000;

/// Something the user can put right. [toString] is shown as it is.
class InputProblem implements Exception {
  const InputProblem(this.message);

  final String message;

  @override
  String toString() => message;
}
