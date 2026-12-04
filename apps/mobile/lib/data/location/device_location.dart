import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../../domain/entities/geo_position.dart';
import '../../domain/errors/local_data_exception.dart';

enum LocationRequirement { serviceDisabled, permissionDeniedForever }

class LocationRequirementException extends LocalDataException {
  const LocationRequirementException(this.requirement, String message)
    : super(LocalDataError.validation, message);

  final LocationRequirement requirement;
}

Future<bool> openDeviceLocationSettings() => Geolocator.openLocationSettings();

Future<bool> openDeviceAppSettings() => Geolocator.openAppSettings();

Future<GeoPosition> locateDevice() async {
  try {
    // Solicitar primero el permiso nativo en tiempo de ejecución para que el
    // diálogo del sistema aparezca directamente al tocar "Usar mi ubicación".
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationRequirementException(
        LocationRequirement.permissionDeniedForever,
        'Permiso de ubicación bloqueado. Actívalo en Ajustes y vuelve a la app.',
      );
    }
    if (permission == LocationPermission.denied) {
      throw const LocalDataException(
        LocalDataError.validation,
        'Permiso de ubicación denegado. Puedes habilitarlo en Ajustes; la lista de tachos sigue disponible.',
      );
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationRequirementException(
        LocationRequirement.serviceDisabled,
        'Activa la ubicación del dispositivo y vuelve a la app.',
      );
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
    return GeoPosition(position.latitude, position.longitude);
  } on LocalDataException {
    rethrow;
  } on TimeoutException {
    throw const LocalDataException(
      LocalDataError.storage,
      'No se obtuvo ubicación a tiempo. Reintenta al aire libre.',
    );
  } catch (_) {
    throw const LocalDataException(
      LocalDataError.storage,
      'No se pudo obtener tu ubicación. Reintenta.',
    );
  }
}
