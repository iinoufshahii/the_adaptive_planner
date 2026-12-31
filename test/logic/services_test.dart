import 'package:adaptive_planner/Service/category_service.dart';
import 'package:adaptive_planner/Service/focus_service.dart';
import 'package:adaptive_planner/Service/focus_timer_manager.dart';
import 'package:adaptive_planner/Service/task_service.dart';
import 'package:adaptive_planner/models/focus_session.dart';
import 'package:adaptive_planner/models/subtask.dart';
import 'package:adaptive_planner/models/task.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore db;
  late MockFirebaseAuth auth;

  setUp(() {
    db = FakeFirebaseFirestore();
    auth = MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'u1'));
  });

  group('tasks', () {
    late TaskService service;
    setUp(() => service = TaskService(db: db, auth: auth));

    Future<Task> save({TaskRepeat repeat = TaskRepeat.none}) async {
      await service.addTask(Task(
        userId: 'u1',
        title: 'Read chapter',
        deadline: DateTime.now().add(const Duration(hours: 2)),
        priority: TaskPriority.medium,
        category: 'Study',
        requiredEnergy: TaskEnergyLevel.low,
        repeat: repeat,
        subtasks: [Subtask(id: 's1', title: 'Skim')],
      ));
      return (await service.getTasks().first).single;
    }

    test('editing a task keeps subtasks added since the form was opened',
        () async {
      final opened = await save();
      await service.updateTaskSubtasks(opened.id!, ['Take notes']);
      await service.updateTaskDetails(opened.withEdits(
        title: 'Read chapter 2',
        description: null,
        deadline: opened.deadline,
        priority: TaskPriority.high,
        category: 'Study',
        requiredEnergy: TaskEnergyLevel.low,
        repeat: TaskRepeat.none,
      ));
      final saved = (await service.getTasks().first).single;
      expect(saved.title, 'Read chapter 2');
      expect(saved.subtasks.map((s) => s.title), ['Skim', 'Take notes']);
    });

    test('clearing subtasks removes them', () async {
      final task = await save();
      await service.clearSubtasks(task.id!);
      expect((await service.getTasks().first).single.subtasks, isEmpty);
    });

    test('completing a repeating task adds the next one', () async {
      final task = await save(repeat: TaskRepeat.daily);
      await service.setCompleted(task, true);
      final tasks = await service.getTasks().first;
      expect(tasks.map((t) => t.isCompleted), [true, false]);
      expect(tasks.first.completedAt, isNotNull);
      expect(tasks.first.nextTaskId, tasks.last.id);
    });

    test('ticking, unticking and ticking again adds only one copy', () async {
      final task = await save(repeat: TaskRepeat.daily);
      Future<Task> current() async => (await service.getTasks().first).first;
      await service.setCompleted(task, true);
      await service.setCompleted(await current(), false);
      await service.setCompleted(await current(), true);
      expect(await service.getTasks().first, hasLength(2));
    });
  });

  group('categories', () {
    late CategoryService service;
    setUp(() => service = CategoryService(db: db, auth: auth));

    Future<void> addTaskIn(String category) => db
        .collection('tasks')
        .add({'userId': 'u1', 'category': category}).then((_) {});
    Future<String> taskCategory() async =>
        (await db.collection('tasks').get()).docs.single['category'] as String;

    test('a built-in name cannot be added again', () {
      expect(service.addCategory('study'), throwsException);
      expect(service.addCategory('No Category'), throwsException);
    });

    test('a category cannot be renamed to one that exists', () async {
      await service.addCategory('Gym');
      await service.addCategory('Music');
      await expectLater(
          service.updateCategory('Gym', 'music'), throwsException);
      await expectLater(service.updateCategory('Gym', 'Work'), throwsException);
    });

    test('a category can be renamed to change its letter case', () async {
      await service.addCategory('gym');
      await service.updateCategory('gym', 'Gym');
      expect(await service.getAllCategories(), contains('Gym'));
    });

    test('clearing all categories moves their tasks to No Category', () async {
      await service.addCategory('Gym');
      await addTaskIn('Gym');
      await service.clearAllCategories();
      expect(await taskCategory(), 'No Category');
    });
  });

  group('focus timer', () {
    late DateTime t;
    late FocusTimerManager timer;
    void pass(int minutes) {
      t = t.add(Duration(minutes: minutes));
      timer.tick();
    }

    Future<List<FocusSession>> sessions() async {
      await Future<void>.delayed(Duration.zero);
      final snap = await db.collection('focusSessions').get();
      return snap.docs.map(FocusSession.fromDoc).toList();
    }

    setUp(() async {
      t = DateTime(2026, 5, 13, 10);
      timer = FocusTimerManager.forTest(
          service: FocusService(db: db), auth: auth, now: () => t);
      await timer.loadPrefs();
    });
    tearDown(() => timer.dispose());

    test('a break does not overwrite the study time before it', () async {
      timer.startWork();
      pass(25);
      expect(timer.phase, PomodoroPhase.shortBreak);
      pass(3);
      await timer.saveAndEnd();
      expect((await sessions()).single.durationMinutes, 25);
    });

    test('the fourth block is followed by a long break', () {
      final breaks = <PomodoroPhase>[];
      for (var i = 0; i < 4; i++) {
        timer.startWork();
        pass(25);
        breaks.add(timer.phase);
        pass(15);
        expect(timer.phase, PomodoroPhase.idle);
      }
      expect(breaks, [
        PomodoroPhase.shortBreak,
        PomodoroPhase.shortBreak,
        PomodoroPhase.shortBreak,
        PomodoroPhase.longBreak,
      ]);
    });

    test('paused time is not saved as study time', () async {
      timer.startWork();
      pass(10);
      timer.pause();
      pass(30);
      timer.resume();
      pass(2);
      await timer.saveAndEnd();
      expect((await sessions()).single.durationMinutes, 12);
    });

    test('custom break lengths are used by the timer', () {
      timer.setCustomBreaks(shortMinutes: 8, longMinutes: 20);
      timer.startWork();
      pass(25);
      expect(timer.remainingSeconds, 8 * 60);
    });

    test('a session started from a task remembers the task', () async {
      timer.startWork(taskId: 'task1', taskTitle: 'Essay');
      expect(timer.taskTitle, 'Essay');
      expect((await sessions()).single.taskId, 'task1');
    });

    test('signing out clears the timer and the settings', () async {
      timer.startWork();
      await auth.signOut();
      await Future<void>.delayed(Duration.zero);
      expect(timer.phase, PomodoroPhase.idle);
      expect(timer.prefs, isNull);
    });
  });
}
