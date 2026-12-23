class JournalPrompt {
  final String id;
  final String category;
  final String text;
  final bool isAdvanced;

  const JournalPrompt({
    required this.id,
    required this.category,
    required this.text,
    this.isAdvanced = false,
  });
}

class JournalPrompts {
  static const List<JournalPrompt> basic = [
    JournalPrompt(
      id: 'b1',
      category: 'Check-in',
      text: 'What stood out most about today?',
    ),
    JournalPrompt(
      id: 'b2',
      category: 'Energy',
      text: 'When did your energy feel highest today, and what were you doing?',
    ),
    JournalPrompt(
      id: 'b3',
      category: 'Wins',
      text: 'What is one small win you want to remember?',
    ),
    JournalPrompt(
      id: 'b4',
      category: 'Gratitude',
      text: 'Who or what made today a little easier?',
    ),
    JournalPrompt(
      id: 'b5',
      category: 'Clarity',
      text: 'What felt unfinished or heavy on your mind?',
    ),
    JournalPrompt(
      id: 'b6',
      category: 'Tomorrow',
      text: 'What is the single most important thing to focus on tomorrow?',
    ),
    JournalPrompt(
      id: 'b7',
      category: 'Learning',
      text: 'What did you learn or notice today that surprised you?',
    ),
    JournalPrompt(
      id: 'b8',
      category: 'Reset',
      text: 'What can you let go of before starting tomorrow?',
    ),
  ];

  static const List<JournalPrompt> advanced = [
    JournalPrompt(
      id: 'a1',
      category: 'Patterns',
      text: 'Which habit or routine quietly shaped the direction of your week?',
      isAdvanced: true,
    ),
    JournalPrompt(
      id: 'a2',
      category: 'Priorities',
      text: 'Where did your time go today compared to where you wanted it to go?',
      isAdvanced: true,
    ),
    JournalPrompt(
      id: 'a3',
      category: 'Friction',
      text: 'What friction kept pulling you away from deep work, and how can you reduce it by 10%?',
      isAdvanced: true,
    ),
    JournalPrompt(
      id: 'a4',
      category: 'Decisions',
      text: 'What decision are you postponing, and what is the smallest reversible step forward?',
      isAdvanced: true,
    ),
    JournalPrompt(
      id: 'a5',
      category: 'Boundaries',
      text: 'What deserves a firm "not now" this week so you can protect what matters?',
      isAdvanced: true,
    ),
    JournalPrompt(
      id: 'a6',
      category: 'Momentum',
      text: 'What worked well on a difficult day recently that you could repeat tomorrow?',
      isAdvanced: true,
    ),
    JournalPrompt(
      id: 'a7',
      category: 'Values',
      text: 'How well did today’s actions line up with the kind of week you want to live?',
      isAdvanced: true,
    ),
    JournalPrompt(
      id: 'a8',
      category: 'Systems',
      text: 'If next week repeated this exact schedule, what single adjustment would help most?',
      isAdvanced: true,
    ),
  ];
}

