import 'dart:convert';

import 'package:test/test.dart';
import 'package:ziwei_core/ziwei_core.dart';

void main() {
  final base = ConfigLoader.getDefault();
  // 2004 年出生和 2024 流年均为甲干，只有乙干的表不应命中。
  const missingEntry = {
    'type': 'lookup',
    'anchor': 'year_stem',
    'table': {'yi': 3},
  };
  const negative = {'type': 'constant', 'value': -1};

  ZiWeiPlate chart(
    Map<String, Object> rule, {
    String key = 'probe',
    String? flowJson,
  }) {
    final rules = ConfigLoader.overrideWith(
      base,
      starsJson: jsonEncode([
        {'key': key, 'type': 'major', 'rule': rule},
      ]),
      flowJson: flowJson,
    );
    final date = ZiweiDate.fromSolar(
      AstroDateTime(2004, 8, 1, 12, 0),
      gender: Gender.male,
      options: rules.calendarOptions,
    );
    return ZiweiEngine.calculate(date, rules);
  }

  Iterable<int> positions(ZiWeiPlate plate, String key) =>
      plate.palaces.where((p) => p.hasStar(key)).map((p) => p.index);

  final invalidRules = <String, Map<String, Object>>{
    '缺少锚点': {'type': 'anchor_offset', 'anchor': 'missing'},
    '锚点不是整数': {'type': 'anchor_offset', 'anchor': 'year_stem'},
    '缺少查表键': {...missingEntry, 'anchor': 'missing'},
    '查表未命中': missingEntry,
    '缺少偏移量': {
      'type': 'lookup_offset',
      'anchor': 'year_stem',
      'table': {'jia': 2},
      'shift_anchor': 'missing',
    },
    '偏移规则查表未命中': {
      ...missingEntry,
      'type': 'lookup_offset',
      'shift_anchor': 'hour',
    },
    '组合规则中途失败': {
      'type': 'pipeline',
      'steps': [
        {'type': 'constant', 'value': 4},
        missingEntry,
      ],
    },
  };

  for (final entry in invalidRules.entries) {
    test('本命星：${entry.key}时跳过安星', () {
      final plate = chart(entry.value);
      expect(plate.ruleset.getStarRule('probe'), isNotNull);
      expect(positions(plate, 'probe'), isEmpty);
    });
  }

  test('流曜跳过查表失败及缺失的本命星锚点，保留有效的天府锚点', () {
    final plate = chart(
      missingEntry,
      key: 'ziwei',
      flowJson: jsonEncode([
        {'key': 'flow_miss', 'rule': missingEntry},
        for (final anchor in ['ziwei', 'tianfu'])
          {
            'key': 'flow_from_$anchor',
            'rule': {'type': 'anchor_offset', 'anchor': anchor},
          },
      ]),
    );
    final manager = ZiweiLimitManager(plate)..setYear(2024);
    final flow = manager.dynamicPlate;
    expect(positions(flow, 'flow_year_miss'), isEmpty);
    expect(positions(flow, 'flow_year_from_ziwei'), isEmpty);
    expect(positions(plate, 'tianfu'), hasLength(1));
    expect(
      positions(flow, 'flow_year_from_tianfu'),
      positions(plate, 'tianfu'),
    );
  });

  test('合法的 -1 仍能落亥宫，也能作为组合规则的负偏移', () {
    expect(positions(chart(negative), 'probe'), [11]);
    final plate = chart({
      'type': 'pipeline',
      'steps': [
        {'type': 'constant', 'value': 4},
        negative,
      ],
    });
    expect(positions(plate, 'probe'), [3]);
  });
}
