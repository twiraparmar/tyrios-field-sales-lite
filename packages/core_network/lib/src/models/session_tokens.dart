import 'dart:convert';

enum Role { rep, manager }

class Identity {
  const Identity(this.id, this.role);
  final String id;
  final Role role;
  factory Identity.fromJwt(String jwt) {
    final parts = jwt.split('.');
    if (parts.length != 3) throw const FormatException('Invalid token');
    final data = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    ) as Map<String, dynamic>;
    return Identity(
      data['sub'] as String,
      Role.values.byName(data['role'] as String),
    );
  }
}

class Tokens {
  const Tokens(this.access, this.refresh);
  final String access;
  final String refresh;
  factory Tokens.fromJson(Map<String, dynamic> json) =>
      Tokens(json['accessToken'] as String, json['refreshToken'] as String);
  Map<String, dynamic> toJson() => {
    'accessToken': access,
    'refreshToken': refresh,
  };
  Identity get identity => Identity.fromJwt(access);
}
