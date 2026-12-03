class InstitutionalAccountPolicy {
  static const domain = 'alumnos.unp.edu.pe';
  static const signInError =
      'No se pudo iniciar sesión con esa cuenta. Q´UPA WASI UNP es solo para cuentas @alumnos.unp.edu.pe — intenta con tu correo institucional.';

  static bool allows(String? email) =>
      RegExp(r'^[^@\s]+@alumnos\.unp\.edu\.pe$')
          .hasMatch(email?.trim().toLowerCase() ?? '');
}
