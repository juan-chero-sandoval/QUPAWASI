class InstitutionalAccountPolicy {
  static const domain = 'alumnos.unp.edu.pe';
  static const signInError =
      'Cuenta no autorizada. Ingresa con tu correo @alumnos.unp.edu.pe.';

  static bool allows(String? email) =>
      RegExp(r'^[^@\s]+@alumnos\.unp\.edu\.pe$')
          .hasMatch(email?.trim().toLowerCase() ?? '');
}
