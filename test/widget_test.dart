import 'package:flutter_test/flutter_test.dart';
import 'package:just_board/common/format.dart';
import 'package:just_board/data/models.dart';

void main() {
  test('D-day 라벨', () {
    expect(dLabel(4), 'D-4');
    expect(dLabel(0), 'D-day');
    expect(dLabel(-2), 'D+2');
  });

  test('남은 날짜는 시각과 상관없이 날짜로만 센다', () {
    final dday = DDay(name: '1100일', date: DateTime(2026, 11, 2));
    expect(dday.daysLeft(DateTime(2026, 10, 26, 23, 59)), 7);
  });

  test('남은 시간 표시', () {
    final now = DateTime(2026, 10, 26, 12);
    expect(timeUntil(DateTime(2026, 10, 26, 12, 25), now), '25분 뒤');
    expect(timeUntil(DateTime(2026, 10, 26, 21), now), '9시간 뒤');
  });

  test('한국어 날짜', () {
    expect(koreanDate(DateTime(2026, 10, 26)), '10월 26일 월요일');
  });

  test('오늘 기준 날짜 이름', () {
    final t = DateTime(2026, 12, 21, 23);
    expect(relativeDay(DateTime(2026, 12, 22, 9), t), '내일');
    expect(relativeDay(DateTime(2026, 12, 23), t), '모레');
    expect(relativeDay(DateTime(2026, 12, 24), t), '12.24 목');
  });

  test('반복 D-day는 다음 날짜로 센다 (없는 날은 그달 마지막 날)', () {
    final today = DateTime(2026, 12, 21);
    final anniv = DDay(
      name: '3주년',
      date: DateTime(2023, 10, 30),
      repeat: DDay.yearly,
    );
    expect(anniv.nextDate(today), DateTime(2027, 10, 30));
    expect(anniv.daysLeft(DateTime(2027, 10, 30)), 0);
    expect(anniv.occursOn(DateTime(2026, 10, 30)), isTrue);

    final leap = DDay(
      name: '윤일',
      date: DateTime(2024, 2, 29),
      repeat: DDay.yearly,
    );
    expect(leap.nextDate(today), DateTime(2027, 2, 28));

    final pay = DDay(
      name: '월급',
      date: DateTime(2026, 1, 31),
      repeat: DDay.monthly,
    );
    expect(pay.nextDate(today), DateTime(2026, 12, 31));
    expect(pay.nextDate(DateTime(2027, 2, 1)), DateTime(2027, 2, 28));

    // 처음 날짜가 아직 안 왔으면 그날
    final later = DDay(
      name: '첫날',
      date: DateTime(2027, 3, 1),
      repeat: DDay.monthly,
    );
    expect(later.nextDate(today), DateTime(2027, 3, 1));
    // 한 번짜리는 지나면 음수
    expect(DDay(name: '끝', date: DateTime(2026, 12, 1)).daysLeft(today), -20);
  });
}
