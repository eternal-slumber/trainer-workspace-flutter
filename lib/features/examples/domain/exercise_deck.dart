class ExerciseCard {
  const ExerciseCard(this.id, this.title, this.query, this.loadType);
  final int id;
  final String title, query, loadType;
}

const exerciseCards = [
  ExerciseCard(1, 'Приседания', 'ноги сила приседания', 'strength'),
  ExerciseCard(2, 'Лёгкий бег', 'кардио бег выносливость', 'cardio'),
  ExerciseCard(3, 'Разминка плеч', 'плечи разминка', 'warmup'),
  ExerciseCard(4, 'Растяжка', 'подвижность растяжка', 'mobility'),
];

class ExerciseDeck {
  String query = '';
  List<ExerciseCard> cards = exerciseCards;
  int index = 0;
  final ratings = <int, bool>{};
  ExerciseCard? get current =>
      index >= 0 && index < cards.length ? cards[index] : null;

  void nextCard() {
    if (index < cards.length - 1) index++;
  }

  void previousCard() {
    if (index > 0) index--;
  }

  void search(String value) {
    final q = value.trim();
    if (q.length > 100) throw ArgumentError('Поиск — не более 100 символов.');
    query = q;
    cards = exerciseCards
        .where(
          (card) => '${card.title} ${card.query}'.toLowerCase().contains(
            q.toLowerCase(),
          ),
        )
        .toList();
    index = 0;
  }

  void rate(int expectedId, bool liked) {
    if (current?.id != expectedId) return;
    ratings[expectedId] = liked;
    index++;
  }

  void restart() {
    query = '';
    cards = exerciseCards;
    index = 0;
    ratings.clear();
  }
}
