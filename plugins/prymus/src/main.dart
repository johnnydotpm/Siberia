import 'dart:convert';

import 'package:diary_sdk/protocol.dart';

import 'signature.dart';

const service = 'https://cpdklaser.zeto.bialystok.pl';

class Prymus {
  Prymus(this.session, this.input, this.http);

  final Map session;
  final Map input;
  final Function http;

  Future<Map> snapshot(bool enrolling) async {
    final token = requiredString(session['token']);
    final prefix = requiredString(session['prefix']);
    final mobileId = requiredString(session['mobileId']);
    final signature = securityToken(prefix, token, DateTime.now());
    final response = await transport(
      http,
      'GET',
      '$service/api/pobierzDaneUcznia?token=${part(token)}'
          '&securityToken=$signature&mobileId=${part(mobileId)}'
          '&ver=1.2.68&apiVersion=16',
      {'Accept': 'application/json'},
      null,
      false,
    );
    if (enrolling && (response['status'] == 401 || response['status'] == 403)) {
      throw 'invalid_credentials';
    }
    checkStatus(response);
    final data = object(jsonDecode(requiredString(response['body'])));
    if (data['system_message'] != null) {
      final message = object(data['system_message']);
      if (string(message['code']) == '1') throw 'unsupported_version';
      if (data['ExternalId'] == null) throw 'account_action_required';
    }
    if (data['ExternalId'] == null && enrolling) throw 'invalid_credentials';
    return data;
  }

  Future<Map> authenticate() async {
    final token = string(input['token']).trim();
    final prefix = string(input['applicationPrefix']);
    final mobileId = string(input['mobileId']).trim();
    if (token.length != 10 || prefix.trim().isEmpty || mobileId.isEmpty) {
      throw 'invalid_input';
    }
    session.addAll({
      'token': token,
      'prefix': prefix,
      'mobileId': mobileId,
      'origins': [service],
    });
    final data = await snapshot(true);
    final id = identity(data['ExternalId']);
    final name = fullName(data['FirstName'], data['LastName']);
    session['account'] = {
      'id': id,
      'name': name.isEmpty ? id : name,
      'school': string(data['SchoolName']),
      'parent': false,
    };
    return {'owner': id};
  }

  Future<Map> read(String op) async {
    final account = object(session['account']);
    final id = identity(account['id']);
    if (identity(input['pupilId']) != id) throw 'invalid_input';
    final data = await snapshot(false);
    if (identity(data['ExternalId']) != id) throw 'protocol_error';

    final projection = Projection(
      id,
      string(data['ActualSchoolYear']),
      string(data['ActualTermShortcut']),
    );
    if (op == 'grades') return projection.grades(data);
    if (op == 'attendance') return projection.attendance(data);
    if (op == 'homework') return projection.homework(data);
    if (op == 'timetable') {
      return projection.timetable(
        data,
        requiredString(input['dateFrom']),
        requiredString(input['dateTo']),
      );
    }
    return projection.announcements(data);
  }

  Future<dynamic> operation(String op) async {
    if (op == 'authenticate') return authenticate();
    if (op == 'accounts') return [object(session['account'])];
    if (const [
      'grades',
      'attendance',
      'homework',
      'timetable',
      'announcements',
    ].contains(op)) {
      return read(op);
    }
    throw 'unsupported_operation';
  }
}

String fullName(dynamic first, dynamic last) =>
    '${string(first)} ${string(last)}'.trim();

int semester(dynamic term) {
  final value = string(term);
  if (value == '1' || value == 'I') return 1;
  if (value == '2' || value == 'II') return 2;
  return 0;
}

class Projection {
  Projection(this.pupil, this.year, this.term);

  final String pupil;
  final String year;
  final String term;

  List<dynamic> rows(Map data, String key, bool required) {
    final raw = data[key];
    if (raw == null) {
      if (required) throw 'module_unavailable';
      return [];
    }
    final List<dynamic> selected = [];
    for (final entry in array(raw)) {
      final row = object(entry);
      final student = string(row['StudentId']);
      final schoolYear = string(row['SchoolYear']);
      if ((student.isEmpty || student == pupil) &&
          (year.isEmpty || schoolYear.isEmpty || schoolYear == year)) {
        selected.add(row);
      }
    }
    return selected;
  }

  Map context() => {'schoolYear': year, 'term': term};

  Map grades(Map data) {
    final List<dynamic> items = [];
    final Map gradeIds = {};
    for (final entry in rows(data, 'Marks', true)) {
      final row = object(entry);
      final id = identity(row['ExternalId']);
      final when = date(row['ReceivedDate']);
      final subject = string(row['SchoolSubject']);
      final weight = double.tryParse(string(row['Weight'])) ?? 0.0;
      final period = semester(row['TermShortcut']);
      final previous = string(row['PreviousMark']);
      final grade = {
        'id': id,
        'subject': subject,
        'value': string(row['Mark']),
        'description': string(row['Comment']),
        'date': when,
        'weight': weight > 0 && weight.isFinite ? weight : 0,
        'semester': period,
        'category': string(row['Category']),
        'assessment': 'current',
        'countsToAverage': flag(row['IncludeToAverage']),
        'term': string(row['TermShortcut']),
      };
      if (previous.isNotEmpty) grade['previousValue'] = previous;
      if (row['CorrectMarkDate'] != null) {
        grade['correctedAt'] = date(row['CorrectMarkDate']);
      }
      if (gradeIds.containsKey(id)) throw 'protocol_error';
      gradeIds[id] = true;
      items.add(grade);
    }

    final List<dynamic> comparisons = [];
    final comparisonRows = rows(data, 'MarksResults', false).where((entry) {
      final row = object(entry);
      return row['MarkExternalId'] != null &&
          gradeIds.containsKey(identity(row['MarkExternalId'])) &&
          row['AllStudentMarks'] != null;
    });
    for (final entry in comparisonRows) {
      final row = object(entry);
      final gradeId = identity(row['MarkExternalId']);
      final List<dynamic> distribution = [];
      for (final mark in array(row['AllStudentMarks'])) {
        final bucket = object(mark);
        final value = string(bucket['Mark']);
        final count = int.tryParse(string(bucket['Count']));
        if (value.isNotEmpty && count != null && count >= 0) {
          distribution.add({'mark': value, 'count': count});
        }
      }
      comparisons.add({
        'gradeId': gradeId,
        'areaId': string(row['MarkAreaId']),
        'distribution': distribution,
      });
    }

    final List<dynamic> averages = [];
    for (final entry in rows(data, 'MarkAverage', false)) {
      final row = object(entry);
      averages.add({
        'subject': row['SchoolSubject'],
        'value': row['Mark'],
        'classMark': row['ClassMark'],
        'type': string(row['Type']),
        'term': string(row['TermShortcut']),
        'schoolYear': string(row['SchoolYear']),
      });
    }
    final List<dynamic> finals = [];
    for (final entry in rows(data, 'MarkFinal', false)) {
      final row = object(entry);
      finals.add({
        'id': identity(row['ExternalId']),
        'subject': string(row['SchoolSubject']),
        'value': string(row['Mark']),
        'type': string(row['Type']),
        'term': string(row['TermShortcut']),
        'proposed': flag(row['ProposedMark']),
      });
    }
    final metadata = context();
    metadata.addAll({
      'averages': averages,
      'finalMarks': finals,
      'classComparisons': comparisons,
    });
    return module(items, metadata);
  }

  Map attendance(Map data) {
    final List<dynamic> items = [];
    for (final entry in rows(data, 'Attendance', true)) {
      final row = object(entry);
      final late = string(row['LatenessStatus']);
      final excused = string(row['ExcusedAbsenceStatus']);
      var kind = 'other';
      var symbol = '?';
      if (late == '1') {
        kind = 'late';
        symbol = 'S';
      } else if (late == '0' && excused == '1') {
        kind = 'absentExcused';
        symbol = 'U';
      } else if (late == '0' && excused == '0') {
        kind = 'absent';
        symbol = 'N';
      }
      items.add({
        'id': identity(row['ExternalId']),
        'date': date(row['AbsenceDate']),
        'lessonNumber': int.parse(string(row['LessonNumber'])),
        'subject': string(row['SchoolSubject']),
        'type': symbol,
        'symbol': symbol,
        'kind': kind,
        'semester': semester(row['TermShortcut']),
        'excusedStatus': row['ExcusedAbsenceStatus'],
        'latenessStatus': row['LatenessStatus'],
        'excusedDate': row['ExcusedDate'],
        'term': string(row['TermShortcut']),
      });
    }

    final List<dynamic> statistics = [];
    for (final entry in rows(data, 'AttendanceStatistics', false)) {
      final row = object(entry);
      statistics.add({
        'schoolYear': string(row['SchoolYear']),
        'term': string(row['TermShortcut']),
        'month': row['PercentageMonthPresence'],
        'termPresence': row['PercentageTermPresence'],
        'schoolYearPresence': row['PercentageSchoolYearPresence'],
      });
    }
    final metadata = context();
    metadata['percentages'] = statistics;
    final result = module(items, metadata);
    // The source supplies exceptions and separate official percentages.
    result['complete'] = false;
    return result;
  }

  Map timetable(Map data, String from, String to) {
    final List<dynamic> items = [];
    final week = rows(data, 'Timetable', true).where((entry) {
      final on = day(DateTime.parse(requiredString(object(entry)['Date'])));
      return on.compareTo(from) >= 0 && on.compareTo(to) <= 0;
    });
    for (final entry in week) {
      final row = object(entry);
      final on = day(DateTime.parse(requiredString(row['Date'])));
      final start = date('${on}T${requiredString(row['TimeFrom'])}');
      final end = date('${on}T${requiredString(row['TimeTo'])}');
      if (!DateTime.parse(end).isAfter(DateTime.parse(start))) {
        throw 'protocol_error';
      }
      items.add({
        'id': jsonEncode([on, identity(row['ExternalId'])]),
        'subject': string(row['SchoolSubject']),
        'teacher': fullName(row['TeacherFirstName'], row['TeacherLastName']),
        'room': string(row['Room']),
        'start': start,
        'end': end,
        'number': int.tryParse(string(row['LessonNumber'])),
      });
    }
    return module(items, context());
  }

  Map homework(Map data) {
    final List<dynamic> items = [];
    final List<dynamic> withoutDeadline = [];
    for (final entry in rows(data, 'Tasks', true)) {
      final row = object(entry);
      final deadline = string(row['Deadline']);
      final item = {
        'id': identity(row['ExternalId']),
        'title': string(row['Title']),
        'subject': '',
        'description': string(row['Message']),
        'teacher': string(row['Teacher']),
        'kind': 'homework',
        'completed': flag(row['Completed']),
      };
      if (deadline.isEmpty) {
        withoutDeadline.add(item);
      } else {
        item['date'] = date(deadline);
        items.add(item);
      }
    }
    final metadata = context();
    metadata['withoutDeadline'] = withoutDeadline;
    return module(items, metadata);
  }

  Map announcements(Map data) {
    final List<dynamic> items = [];
    // This release enrolls the pupil only. Parent mode is a separate grant.
    final studentAnnouncements = rows(
      data,
      'Announcements',
      true,
    ).where((entry) => object(entry)['ForStudent'] == 't');
    for (final entry in studentAnnouncements) {
      final row = object(entry);
      items.add({
        'id': identity(row['ExternalId']),
        'title': string(row['Title']),
        'content': string(row['Description']),
        'author': string(row['UserName']),
        'createdAt': date(row['Date']),
        'read': string(row['ReadDate']).isNotEmpty,
      });
    }
    return module(items, context());
  }
}

Future<String> main(String request, Function callback) async {
  final value = object(jsonDecode(request));
  final plugin = Prymus(
    object(value['state']),
    object(value['input']),
    callback,
  );
  final data = await plugin.operation(requiredString(value['operation']));
  return jsonEncode(result(data, plugin.session));
}
