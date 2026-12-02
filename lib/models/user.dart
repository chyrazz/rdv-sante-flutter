import '../core/json_util.dart';

enum Role { patient, doctor }

extension RoleX on Role {
  String get code => this == Role.doctor ? 'DOCTOR' : 'PATIENT';
  String get label => this == Role.doctor ? 'Médecin' : 'Patient';
}

Role roleFromCode(String? c) => c == 'DOCTOR' ? Role.doctor : Role.patient;

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.role,
    this.email = '',
    this.emailVerified = true,
  });

  final String id;
  final String name;
  final Role role;
  final String email;
  final bool emailVerified;

  bool get isDoctor => role == Role.doctor;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: asStr(j['id']),
        name: asStr(j['name']),
        role: roleFromCode(asStr(j['role'])),
        email: asStr(j['email']),
        emailVerified: j['emailVerified'] == null ? true : asBool(j['emailVerified']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'role': role.code,
        'email': email,
        'emailVerified': emailVerified,
      };

  AppUser withEmail(String e) => AppUser(
      id: id, name: name, role: role, email: e, emailVerified: emailVerified);
}
