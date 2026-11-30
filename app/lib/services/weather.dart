import 'dart:convert';

import 'package:http/http.dart' as http;

import 'device_bridge.dart';
import 'settings.dart';

/// Weather from Open-Meteo (free, no API key).
class Weather {
  static const _codes = {
    0: 'clear sky', 1: 'mainly clear', 2: 'partly cloudy', 3: 'overcast',
    45: 'fog', 48: 'fog', 51: 'light drizzle', 53: 'drizzle', 55: 'heavy drizzle',
    61: 'light rain', 63: 'rain', 65: 'heavy rain', 66: 'freezing rain', 67: 'freezing rain',
    71: 'light snow', 73: 'snow', 75: 'heavy snow', 80: 'rain showers', 81: 'rain showers',
    82: 'violent rain showers', 95: 'thunderstorm', 96: 'thunderstorm with hail', 99: 'thunderstorm with hail',
  };

  /// Returns a compact JSON-able map, or {'error': ...}.
  static Future<Map<String, dynamic>> get({String? city}) async {
    try {
      double? lat, lon;
      String place = '';
      final wanted = (city ?? '').trim();

      if (wanted.isEmpty && await Phone.locationGranted()) {
        final loc = await Phone.lastLocation();
        if (loc != null) {
          lat = loc.$1;
          lon = loc.$2;
          place = 'your location';
        }
      }
      if (lat == null) {
        final q = wanted.isNotEmpty ? wanted : NiaSettings.city;
        if (q.isEmpty) return {'error': 'No location. Ask the user for their city or to allow location.'};
        final g = await http.get(Uri.parse(
            'https://geocoding-api.open-meteo.com/v1/search?count=1&name=${Uri.encodeComponent(q)}'));
        final res = (jsonDecode(g.body)['results'] as List<dynamic>?) ?? [];
        if (res.isEmpty) return {'error': 'Could not find "$q".'};
        lat = (res[0]['latitude'] as num).toDouble();
        lon = (res[0]['longitude'] as num).toDouble();
        place = '${res[0]['name']}, ${res[0]['country'] ?? ''}';
      }

      final r = await http.get(Uri.parse('https://api.open-meteo.com/v1/forecast'
          '?latitude=$lat&longitude=$lon&timezone=auto&forecast_days=2'
          '&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m'
          '&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code'));
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      final c = j['current'] as Map<String, dynamic>;
      final d = j['daily'] as Map<String, dynamic>;
      String desc(dynamic code) => _codes[(code as num).toInt()] ?? 'mixed';
      return {
        'place': place,
        'now': {
          'tempC': c['temperature_2m'],
          'feelsLikeC': c['apparent_temperature'],
          'humidity': c['relative_humidity_2m'],
          'windKmh': c['wind_speed_10m'],
          'conditions': desc(c['weather_code']),
        },
        'today': {
          'minC': d['temperature_2m_min'][0],
          'maxC': d['temperature_2m_max'][0],
          'rainChance': d['precipitation_probability_max'][0],
          'conditions': desc(d['weather_code'][0]),
        },
        'tomorrow': {
          'minC': d['temperature_2m_min'][1],
          'maxC': d['temperature_2m_max'][1],
          'rainChance': d['precipitation_probability_max'][1],
          'conditions': desc(d['weather_code'][1]),
        },
      };
    } catch (e) {
      return {'error': 'Weather service unreachable'};
    }
  }
}
