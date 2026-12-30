import 'package:flutter_test/flutter_test.dart';
import 'package:tr_workspace/features/workspace/presentation/training_tile.dart';

void main() {
  test(
    'elapsed time compares full instants across offsets and end boundary',
    () {
      final item = <String, dynamic>{
        'status': 'planned',
        'ends_at': '2026-11-16T11:45:00+03:00',
      };
      expect(
        trainingTimeHasPassed(
          item,
          DateTime.parse('2026-11-16T10:09:00+03:00'),
        ),
        isFalse,
      );
      final end = DateTime.parse('2026-11-16T08:45:00Z');
      expect(
        trainingTimeHasPassed(
          item,
          end.subtract(const Duration(microseconds: 1)).toLocal(),
        ),
        isFalse,
      );
      expect(trainingTimeHasPassed(item, end), isFalse);
      expect(
        trainingTimeHasPassed(
          item,
          end.add(const Duration(microseconds: 1)).toLocal(),
        ),
        isTrue,
      );
      expect(
        trainingTimeHasPassed(
          item,
          DateTime.parse('2026-11-15T23:59:00+03:00'),
        ),
        isFalse,
      );
      expect(
        trainingTimeHasPassed(
          item,
          DateTime.parse('2026-11-17T10:09:00+03:00'),
        ),
        isTrue,
      );
      expect(item['status'], 'planned');
    },
  );

  test('elapsed indicator is hidden for completed and cancelled training', () {
    final now = DateTime.parse('2026-11-16T12:00:00+03:00');
    for (final status in ['planned', 'completed', 'cancelled']) {
      final item = <String, dynamic>{
        'status': status,
        'ends_at': '2026-11-16T08:45:00Z',
      };
      expect(trainingTimeHasPassed(item, now), status == 'planned');
      expect(item['status'], status);
    }
  });
}
