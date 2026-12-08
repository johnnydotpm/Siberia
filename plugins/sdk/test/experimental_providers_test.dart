import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:siberia_plugins/siberia_plugins.dart';
import 'package:test/test.dart';

import 'plugins_test.dart' show MemoryHttp;
import 'providers_test.dart' show jsonReply;

const school = 'https://school.example';
const pupil = 'synthetic-pupil';
const prefix = ' synthetic UTF-8 ż ';
const token = 'ABC+&=0123';
const mobileId = 'authorized/synthetic id';

Future<InstalledPlugin> release(String id) async {
  final dir = Directory('../$id/0.1.0');
  final manifest = PluginManifest.fromJson(
    jsonDecode(File('${dir.path}/manifest.json').readAsStringSync()),
  );
  final temp = await Directory.systemTemp.createTemp('integration-');
  addTearDown(() => temp.delete(recursive: true));
  return PluginStore(
    directory: temp,
    client: Dio()
      ..httpClientAdapter = MemoryHttp(
        (_) => ResponseBody.fromBytes(
          File('${dir.path}/plugin.evc').readAsBytesSync(),
          200,
        ),
      ),
  ).install(manifest);
}

const mobiLogin = {
  'server': school,
  'email': ' fixture@example.invalid ',
  'password': '  +&=ę  ',
};
const mobiIdentity = {
  'id_global': 123,
  'login': 'school-pupil',
  'type': '4',
  'sync_url': '$school/sync/v2?school=7',
};

const prymusLogin = {
  'token': ' $token ',
  'applicationPrefix': prefix,
  'mobileId': mobileId,
};
const fixture = {
  'ExternalId': pupil,
  'FirstName': 'Fixture',
  'LastName': 'Pupil',
  'SchoolName': 'Fixture School',
  'ActualSchoolYear': '2026/2027',
  'ActualTermShortcut': 'I',
};

String signature(DateTime at) {
  String hash(String text) => sha256.convert(utf8.encode(text)).toString();
  final hour = at
      .toUtc()
      .add(const Duration(hours: 1))
      .toIso8601String()
      .substring(0, 13)
      .replaceFirst('T', ' ');
  return hash(hash('$prefix$hour') + hash(token));
}

void main() {
  test(
    'mobiDziennik validates school sync and rotates opaque credentials',
    () async {
      final plugin = await release('mobidziennik');
      final requests = <RequestOptions>[];
      final network = MemoryHttp((request) {
        requests.add(request);
        final form = Uri.splitQueryString(request.data as String);
        expect(request.method, 'POST');
        expect(jsonDecode(form['device']!), {'platform': 'App browser'});
        expect(form['email'], 'fixture@example.invalid');
        if (requests.length == 1) {
          expect(
            request.uri.toString(),
            'https://mobidziennik.pl/logowanieapp',
          );
          expect(form['api2'], 'true');
          expect(form['hash'], 'true');
          expect(form['haslo'], '  +&=ę  ');
          return jsonReply(mobiIdentity);
        }
        expect(request.uri.toString(), '$school/sync/v2?school=7');
        expect(form['login'], 'school-pupil');
        expect(form['page'], 'glowna');
        expect(form['lekcje'], '{}');
        expect(form['formularze'], '{}');
        expect(form, isNot(contains('akcja')));
        if (requests.length == 2) {
          expect(form['haslo'], '  +&=ę  ');
          expect(form['haslo_hash'], '');
        } else {
          expect(form, isNot(contains('haslo')));
          expect(form['haslo_hash'], 'opaque-hash');
          expect(form['ciasteczko_autoryzacji'], 'opaque-key');
        }
        return jsonReply({
          'user': {
            ...mobiIdentity,
            'password_hash': 'opaque-hash',
            'auth_key': 'opaque-key',
          },
          'templates': {'js': 'fixture source'},
        });
      });
      final runtime = PluginRuntime(client: Dio()..httpClientAdapter = network);
      final auth = await runtime.invoke(
        plugin,
        operation: 'authenticate',
        input: mobiLogin,
      );
      expect(auth.errorCode, isNull);
      expect(auth.data, {'owner': '123'});
      expect(auth.state['origins'], [school]);
      final accounts = await runtime.invoke(
        plugin,
        operation: 'accounts',
        state: auth.state,
        accountOrigins: {school},
      );
      expect(accounts.errorCode, isNull);
      expect(accounts.data, [
        {
          'id': jsonEncode([school, 'school-pupil']),
          'name': 'school-pupil',
          'school': 'school.example',
          'parent': false,
        },
      ]);
      expect(accounts.state, isNot(contains('password')));
      expect(accounts.state, isNot(contains('templates')));
      final restored = await runtime.invoke(
        plugin,
        operation: 'accounts',
        state: accounts.state,
        accountOrigins: {school},
      );
      expect(restored.errorCode, isNull);
      expect(requests, hasLength(3));
      await expectLater(
        runtime.invoke(plugin, operation: 'grades', state: accounts.state),
        throwsA(
          isA<PluginException>().having(
            (e) => e.code,
            'code',
            'unsupported_operation',
          ),
        ),
      );
    },
  );

  test(
    'mobiDziennik rejects an unexpected origin and reports approval',
    () async {
      final plugin = await release('mobidziennik');
      var changed = true;
      final network = MemoryHttp((request) {
        if (request.uri.host == 'mobidziennik.pl') {
          return jsonReply({
            ...mobiIdentity,
            if (changed) 'sync_url': 'https://other.example/sync',
          });
        }
        expect(request.uri.origin, school);
        return jsonReply({
          'error': {'unauthorized': 1},
        });
      });
      final runtime = PluginRuntime(client: Dio()..httpClientAdapter = network);
      Future<PluginResult> enroll() =>
          runtime.invoke(plugin, operation: 'authenticate', input: mobiLogin);
      final denied = await enroll();
      expect(denied.errorCode, 'invalid_origin');
      changed = false;
      final auth = await enroll();
      final approval = await runtime.invoke(
        plugin,
        operation: 'accounts',
        state: auth.state,
        accountOrigins: {school},
      );
      expect(approval.errorCode, 'account_action_required');
    },
  );

  test('Prymus signs the request and maps pupil-owned modules', () async {
    final plugin = await release('prymus');
    final before = DateTime.now();
    var count = 0;
    final requests = <RequestOptions>[];
    Map<String, Object?> response = fixture;
    final network = MemoryHttp((request) {
      count++;
      requests.add(request);
      return jsonReply(response);
    });
    final runtime = PluginRuntime(client: Dio()..httpClientAdapter = network);
    final enrolled = await runtime.invoke(
      plugin,
      operation: 'authenticate',
      input: prymusLogin,
    );
    expect(enrolled.errorCode, isNull);
    final request = requests.single;
    expect(request.uri.origin, 'https://cpdklaser.zeto.bialystok.pl');
    expect(request.uri.path, '/api/pobierzDaneUcznia');
    expect(request.method, 'GET');
    final query = {...request.uri.queryParameters};
    expect(
      query.remove('securityToken'),
      isIn({signature(before), signature(DateTime.now())}),
    );
    expect(query, {
      'token': token,
      'mobileId': mobileId,
      'ver': '1.2.68',
      'apiVersion': '16',
    });
    expect(enrolled.data, {'owner': pupil});
    final accounts = await runtime.invoke(
      plugin,
      operation: 'accounts',
      state: enrolled.state,
    );
    expect(count, 1);
    expect(accounts.data, [
      {
        'id': pupil,
        'name': 'Fixture Pupil',
        'school': 'Fixture School',
        'parent': false,
      },
    ]);
    Future<PluginResult> read(String op, {String pupilId = pupil}) =>
        runtime.invoke(
          plugin,
          operation: op,
          state: accounts.state,
          input: {
            'pupilId': pupilId,
            'dateFrom': '2026-11-09',
            'dateTo': '2026-11-15',
          },
        );

    expect((await read('grades', pupilId: 'other')).errorCode, 'invalid_input');
    expect(count, 1);
    expect((await read('grades')).errorCode, 'module_unavailable');
    response = {...fixture, 'ExternalId': 'other'};
    expect((await read('grades')).errorCode, 'protocol_error');

    response = {
      ...fixture,
      'Marks': [
        {
          'ExternalId': 7,
          'StudentId': pupil,
          'SchoolSubject': 'Math',
          'Mark': '4+',
          'Weight': 2.5,
          'IncludeToAverage': 1,
          'TermShortcut': 'I',
          'ReceivedDate': '2026-11-12 08:00:00',
        },
        {'ExternalId': 99, 'StudentId': 'other'},
      ],
      'MarksResults': [
        {
          'MarkExternalId': 7,
          'MarkAreaId': 'synthetic-area',
          'AllStudentMarks': [
            {'Mark': '4+', 'Count': 3},
          ],
        },
      ],
      'MarkAverage': [
        {'Mark': '4.20', 'Type': 'S', 'ClassMark': 1},
      ],
      'MarkFinal': [
        {'ExternalId': 'final-1', 'Mark': '4', 'ProposedMark': 1, 'Type': 'S'},
      ],
      'Attendance': [
        {
          'ExternalId': 8,
          'AbsenceDate': '2026-11-12',
          'LessonNumber': 2,
          'LatenessStatus': 0,
          'ExcusedAbsenceStatus': 1,
        },
        {
          'ExternalId': 9,
          'AbsenceDate': '2026-11-12',
          'LessonNumber': 3,
          'LatenessStatus': 0,
          'ExcusedAbsenceStatus': 9,
        },
      ],
      'AttendanceStatistics': [
        {'PercentageMonthPresence': '95.25', 'PercentageTermPresence': '0'},
      ],
      'Timetable': [
        {
          'ExternalId': 12,
          'Date': '2026-11-12',
          'TimeFrom': '08:00:00',
          'TimeTo': '08:45:00',
          'LessonNumber': 1,
          'SchoolSubject': 'Math',
        },
        {'ExternalId': 13, 'Date': '2026-11-16'},
      ],
      'Tasks': [
        {
          'ExternalId': 'work',
          'Title': 'Assignment',
          'Deadline': '2026-11-12 08:00:00',
        },
        {'ExternalId': 'undated', 'Title': 'No deadline'},
      ],
      'Announcements': [
        {
          'ExternalId': 'student',
          'Title': 'Announcement',
          'ForStudent': 't',
          'Date': '2026-11-12',
        },
        {
          'ExternalId': 'parent',
          'Title': 'Parent only',
          'ForParent': 't',
          'ForStudent': 'f',
        },
      ],
    };
    Future<Map> module(String name) async {
      final result = await read(name);
      expect(result.errorCode, isNull, reason: name);
      return result.data as Map;
    }

    final grades = await module('grades');
    final grade = (grades['items'] as List).single as Map;
    expect(grade['value'], '4+');
    expect(grade['semester'], 1);
    expect(grade['weight'], 2.5);
    expect(grades['metadata']['averages'].single['value'], '4.20');
    expect(grades['metadata']['finalMarks'].single['proposed'], true);
    expect(grades['metadata']['classComparisons'].single['distribution'], [
      {'mark': '4+', 'count': 3},
    ]);
    final attendance = await module('attendance');
    expect(attendance['complete'], false);
    expect((attendance['items'] as List).map((row) => (row as Map)['kind']), [
      'absentExcused',
      'other',
    ]);
    expect(attendance['metadata']['percentages'].single['month'], '95.25');
    expect(
      attendance['metadata']['percentages'].single['schoolYearPresence'],
      isNull,
    );
    expect(
      (await module('timetable'))['items'].single['start'],
      startsWith('2026-11-12T08:00'),
    );
    expect((await module('announcements'))['items'].single['id'], 'student');
    final homework = await module('homework');
    expect(homework['items'].single['id'], 'work');
    expect(homework['metadata']['withoutDeadline'].single['id'], 'undated');
  });
}
