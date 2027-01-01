/// Journal entry model for personal reflection and mood tracking.
///
/// This file defines:
/// - JournalEntryType enum: full vs moodCheckIn entries
/// - JournalEntry class: Complete journal entry with AI analysis
///
/// Features:
/// - Support for full journal entries and quick mood check-ins
/// - AI-generated feedback and actionable steps
/// - Mood and sentiment tracking
/// - Full Firestore integration
library;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../utils/journal_reflection.dart';

/// Entry type differentiation for journal data.
///
/// - full: Complete journal entry with text, mood, AI feedback
/// - moodCheckIn: Quick mood/energy check-in (minimal data)
///
/// Used for flexible journaling that supports both deep reflection and quick updates.
enum JournalEntryType { full, moodCheckIn }

/// Model representing a journal entry with text content, mood tracking, and AI analysis.
///
/// Supports both full journal entries and quick mood check-in entries.
/// Stores user reflections, AI-generated feedback, and actionable steps for personal growth.
///
/// Key features:
/// - Flexible entry typing (full vs mood check-in)
/// - AI-powered sentiment analysis and feedback
/// - Mood and emotional state tracking
/// - Actionable insights generation
/// - Full Firestore CRUD support
class JournalEntry {
  /// Unique Firestore document ID for this journal entry (null before first save)
  final String? id;

  /// User ID that owns this entry for multi-user data isolation
  final String userId;

  /// Main text content of the journal entry written by the user
  final String text;

  /// Date/timestamp when the entry was created
  final DateTime date;

  /// Optional mood captured during journaling (e.g., 'happy', 'sad', 'anxious')
  final String? mood;

  /// Optional AI-generated feedback analyzing the journal entry sentiment and content
  final String? aiFeedback;

  /// Optional list of actionable steps generated from journal analysis
  final List<String>? actionableSteps;

  /// Entry type indicator: 'full' for complete entries or 'moodCheckIn' for quick check-ins
  /// Enables flexible journaling that supports both deep reflection and quick updates
  final String entryType;

  /// Constructor for creating a JournalEntry instance.
  ///
  /// Parameters:
  /// - [id]: Optional Firestore document ID (null for new entries)
  /// - [userId]: Required user ID for data isolation
  /// - [text]: Required entry text content
  /// - [date]: Required creation date/time
  /// - [mood]: Optional mood state during journaling
  /// - [aiFeedback]: Optional AI-generated analysis
  /// - [actionableSteps]: Optional list of recommended actions
  /// - [entryType]: Entry type (default: 'full' for backward compatibility)
  /// Whether a mood was found. 'Error' only records that the analysis failed.
  bool get hasMood => (mood ?? '').isNotEmpty && mood != 'Error';

  /// Whether the analysis is still running. Entries whose analysis was cut off
  /// stop counting as pending after two minutes.
  bool get isAnalysing =>
      mood == null &&
      DateTime.now().difference(date) < const Duration(minutes: 2);

  JournalEntry({
    this.id,
    required this.userId,
    required this.text,
    required this.date,
    this.mood,
    this.aiFeedback,
    this.actionableSteps,
    this.entryType = 'full',
  });

  /// This entry, with steps made on the device if its analysis failed or was
  /// cut off. A mood it already has is kept.
  JournalEntry withSteps() {
    if (isAnalysing ||
        entryType != 'full' ||
        text.trim().isEmpty ||
        (actionableSteps ?? const []).isNotEmpty) {
      return this;
    }
    final local = reflectOnJournal(text);
    return JournalEntry(
      id: id,
      userId: userId,
      text: text,
      date: date,
      mood: hasMood ? mood : local['mood'] as String,
      aiFeedback:
          hasMood && aiFeedback != null ? aiFeedback : local['feedback'],
      actionableSteps: local['actionableSteps'] as List<String>,
      entryType: entryType,
    );
  }

  /// This entry after an edit, with the feedback on its new text. Feedback
  /// that could not be made is made on the device.
  JournalEntry withText(String text, Map<String, dynamic>? feedback) {
    final made = feedback ?? const <String, dynamic>{};
    final local = reflectOnJournal(text);
    return JournalEntry(
      id: id,
      userId: userId,
      text: text,
      date: date,
      mood: made['mood'] ?? local['mood'],
      aiFeedback: made['aiFeedback'] ?? local['feedback'],
      actionableSteps: List<String>.from(
          made['actionableSteps'] ?? local['actionableSteps']),
      entryType: entryType,
    );
  }

  /// Converts JournalEntry to a Map for Firestore storage.
  ///
  /// Handles serialization of all fields including nested lists.
  ///
  /// Returns: Map ready for Firestore storage
  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'text': text,
      'date': Timestamp.fromDate(date),
      'mood': mood,
      'aiFeedback': aiFeedback,
      'actionableSteps': actionableSteps,
      'entryType': entryType,
    };
  }

  /// Factory constructor to create JournalEntry from Firestore Map data.
  ///
  /// Safely handles:
  /// - Optional fields with null preservation
  /// - Timestamp to DateTime conversion
  /// - Dynamic list casting to List<String>
  /// - Backward compatibility for missing entryType
  ///
  /// Parameters:
  /// - [map]: Firestore document data
  /// - [documentId]: Firestore document ID
  ///
  /// Returns: JournalEntry instance with all fields safely initialized
  factory JournalEntry.fromMap(Map<String, dynamic> map, String documentId) {
    return JournalEntry(
      id: documentId,
      userId: map['userId'] ?? '',
      text: map['text'] ?? '',
      date: (map['date'] as Timestamp).toDate(),
      mood: map['mood'],
      aiFeedback: map['aiFeedback'],
      actionableSteps: map['actionableSteps'] != null
          ? List<String>.from(map['actionableSteps'])
          : null,
      entryType: map['entryType'] ?? 'full',
    );
  }
}
