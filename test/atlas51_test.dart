import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/studio.dart';
import 'package:jarvis/personal.dart';
import 'package:jarvis/memory.dart';
import 'package:jarvis/plans.dart';
import 'package:jarvis/outgoing.dart';
import 'package:jarvis/extras.dart';

void main() {
  test('Season, date overrides and opt-out', () {
    final p = Personal();
    expect(themeFor(p, DateTime(2026, 1)), isNull);
    p.data.addAll({'season': 1, 'holidays': true});
    expect(themeFor(p, DateTime(2026, 1)), 4);
    p.data['holidays'] = false;
    expect(themeFor(p, DateTime(2026, 1)), 0);
    expect(themeFor(p, DateTime(2026, 6)), 2);
    p.data['holidays'] = true;
    expect(themeFor(p, DateTime(2026, 10, 31)), 7);
    expect(soundNames.keys.every(p.enabled), isTrue);
  });
  test('Contacts, habits and conflicting information', () {
    const f = [
      'Контакт Анна · сестра',
      'Анна живёт в Омске',
      'Я люблю чай',
      'Я не люблю чай',
    ];
    expect(PeopleBook.profiles(f)['Анна'], hasLength(2));
    expect(Memory.category(f.first), 4);
    expect(Memory.conflict(f[2], f[3]), isTrue);
    expect(
      Memory.fromDraft(true, true, [
        'Я живу в городе Брянск',
        'Проживаю в Брянск',
      ]).facts,
      hasLength(1),
    );
    expect(
      PeopleBook.preference(List.filled(3, 'Включи музыку'), []),
      isNotNull,
    );
    expect(PeopleBook.preference(List.filled(2, 'Включи музыку'), []), isNull);
  });
  test('Only explicit requests can be forwarded', () {
    expect(delivery('Скинь маме в телеграм: я еду')?.body, 'я еду');
    expect(requestsDelivery('Скажи ему что мы обсуждали'), isTrue);
    expect(requestsDelivery('не отправляй сообщение'), isFalse);
    expect(
      delivery('Можешь написать маме в WhatsApp: спасибо')?.compose,
      isTrue,
    );
    expect(voiceSteps('Включи фонарик и включи музыку'), hasLength(2));
    expect(voiceSteps('Включи фонарик и напиши маме в Telegram: рад'), isEmpty);
  });
  test('Natural language rules are bounded', () {
    expect(
      naturalRule('Если заряд меньше 15%, напомни взять зарядку')?.$1['level'],
      15,
    );
    expect(
      naturalRule('Каждое утро в 7:40 рассказывай погоду в Москве и планы')
          ?.$1['minute'],
      460,
    );
    expect(
      naturalRule('Когда подключаю наушники, открывай Spotify')?.$1['effect'],
      11,
    );
    expect(
      naturalRule('Когда запускаю игру, отключай уведомления')?.$1['trigger'],
      8,
    );
    expect(naturalRule('Когда прихожу домой, включай Wi-Fi')?.$1['effect'], 12);
    expect(naturalRule('Каждый день в 25:05 напомни выйти'), isNull);
    expect(naturalRule('Каждый день отправь сообщение'), isNull);
  });
  test('Beta assets require opt-in and valid metadata', () {
    final r = {
      'tag_name': 'v5.1.1',
      'prerelease': true,
      'assets': [
        {
          'name': 'Atlas-5.1.1.apk',
          'state': 'uploaded',
          'size': 80,
          'digest': "sha256:${'f' * 64}",
          'browser_download_url': 'https://github.com/Disgrace-dev/Atlas/releases/download/v5.1.1/Atlas-5.1.1.apk',
        },
      ],
    };
    expect(UpdateAsset.fromRelease(r, '5.1.1'), isNull);
    expect(UpdateAsset.fromRelease(r, '5.1.1', beta: true), isNotNull);
  });
}
