import 'dart:convert';

import 'package:diary_sdk/protocol.dart';

const loginUrl = 'https://mobidziennik.pl/logowanieapp';

class MobiDziennik {
  MobiDziennik(this.session, this.input, this.http);

  final Map session;
  final Map input;
  final Function http;

  Future<Map> post(String url, Map fields, bool signingIn) async {
    fields['device'] = jsonEncode({'platform': 'App browser'});
    final body = fields.entries
        .map(
          (field) =>
              '${Uri.encodeQueryComponent(string(field.key))}=${Uri.encodeQueryComponent(string(field.value))}',
        )
        .join('&');
    final response = await transport(
      http,
      'POST',
      url,
      {
        'Accept': 'application/json',
        'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
      },
      body,
      true,
    );
    if (signingIn && (response['status'] == 401 || response['status'] == 403)) {
      throw 'invalid_credentials';
    }
    checkStatus(response);
    final value = object(jsonDecode(requiredString(response['body'])));
    if (value['error'] != null) {
      final error = object(value['error']);
      if (flag(error['unauthorized'])) throw 'account_action_required';
      if (flag(error['logout'])) throw 'session_expired';
      if (signingIn && error['type'] != null) throw 'invalid_credentials';
      throw 'protocol_error';
    }
    return value;
  }

  String schoolUrl(dynamic raw) {
    final url = requiredString(raw);
    if (origin(url) != session['schoolOrigin']) throw 'invalid_origin';
    return url;
  }

  Future<Map> authenticate() async {
    final email = string(input['email']).trim();
    final password = string(input['password']);
    if (email.isEmpty || password.isEmpty) throw 'invalid_input';
    final server = baseUrl(input['server']);
    final value = await post(loginUrl, {
      'api2': 'true',
      'email': email,
      'haslo': password,
      'hash': 'true',
    }, true);
    final owner = identity(value['id_global']);
    final login = identity(value['login']);
    final role = string(value['type']);
    if (role != '3' && role != '4') throw 'unsupported_account_role';
    final schoolOrigin = origin(server);
    session['schoolOrigin'] = schoolOrigin;
    final syncUrl = schoolUrl(value['sync_url']);
    session.addAll({
      'origins': [schoolOrigin],
      'owner': owner,
      'login': login,
      'role': role,
      'email': email,
      'syncUrl': syncUrl,
      'password': password,
      'hash': '',
      'authKey': string(value['auth_key']),
    });
    return {'owner': owner};
  }

  Future<List<dynamic>> accounts() async {
    final login = requiredString(session['login']);
    final syncUrl = schoolUrl(session['syncUrl']);
    final role = requiredString(session['role']);
    final fields = {
      'login': login,
      'email': requiredString(session['email']),
      'haslo_hash': string(session['hash']),
      'ciasteczko_autoryzacji': string(session['authKey']),
      'lekcje': '{}',
      'formularze': '{}',
      'page': 'glowna',
    };
    final password = string(session['password']);
    if (password.isNotEmpty) fields['haslo'] = password;

    final value = await post(syncUrl, fields, false);
    final user = object(value['user']);
    if (identity(user['id_global']) != session['owner'] ||
        identity(user['login']) != login ||
        (user['type'] != null && string(user['type']) != role)) {
      throw 'protocol_error';
    }
    if (user['sync_url'] != null) {
      session['syncUrl'] = schoolUrl(user['sync_url']);
    }
    if (user['auth_key'] != null) session['authKey'] = string(user['auth_key']);
    final hash = string(user['password_hash']);
    if (hash.isNotEmpty) {
      session['hash'] = hash;
      session.remove('password');
    }
    final school = requiredString(session['schoolOrigin']);
    return [
      {
        'id': jsonEncode([school, login]),
        'name': login,
        'school': Uri.parse(school).host,
        'parent': role == '3',
      },
    ];
  }
}

Future<String> main(String request, Function callback) async {
  final value = object(jsonDecode(request));
  final plugin = MobiDziennik(
    object(value['state']),
    object(value['input']),
    callback,
  );
  final operation = requiredString(value['operation']);
  if (operation == 'authenticate') {
    return jsonEncode(result(await plugin.authenticate(), plugin.session));
  }
  if (operation == 'accounts') {
    return jsonEncode(result(await plugin.accounts(), plugin.session));
  }
  throw 'unsupported_operation';
}
