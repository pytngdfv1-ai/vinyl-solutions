import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Hora local y clima de una ciudad (Open-Meteo, gratis y sin cuenta).
class RoomWeather {
  static const _cityKey = 'room_city_v1';
  static const defaultCity = 'Montevideo';

  /// Hora local de la ciudad (0..24), código de clima (WMO) y temperatura.
  static final ValueNotifier<double> hour = ValueNotifier<double>(DateTime.now().hour + DateTime.now().minute / 60);
  static final ValueNotifier<int> code = ValueNotifier<int>(0);
  static final ValueNotifier<double?> temp = ValueNotifier<double?>(null);
  static final ValueNotifier<String> city = ValueNotifier<String>(defaultCity);

  static DateTime _at = DateTime(2000);
  static double? _lat, _lon;
  static String _for = '';

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      city.value = p.getString(_cityKey) ?? defaultCity;
    } catch (_) {}
  }

  static Future<bool> setCity(String name) async {
    final ok = await _geocode(name);
    if (!ok) return false;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_cityKey, city.value);
    } catch (_) {}
    await refresh(force: true);
    return true;
  }

  static Future<bool> _geocode(String name) async {
    try {
      final r = await http
          .get(Uri.parse('https://geocoding-api.open-meteo.com/v1/search?name=${Uri.encodeComponent(name)}&count=1&language=es'))
          .timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return false;
      final list = (jsonDecode(r.body)['results'] as List?) ?? const [];
      if (list.isEmpty) return false;
      final m = list.first as Map;
      _lat = (m['latitude'] as num).toDouble();
      _lon = (m['longitude'] as num).toDouble();
      city.value = m['name'] as String? ?? name;
      _for = city.value;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Actualiza hora y clima (como mucho cada 15 minutos).
  static Future<void> refresh({bool force = false}) async {
    if (!force && DateTime.now().difference(_at).inMinutes < 15) return;
    if (_lat == null || _for != city.value) {
      if (!await _geocode(city.value)) return;
    }
    try {
      final r = await http
          .get(Uri.parse('https://api.open-meteo.com/v1/forecast?latitude=$_lat&longitude=$_lon'
              '&current=temperature_2m,weather_code&timezone=auto'))
          .timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return;
      final cur = jsonDecode(r.body)['current'] as Map;
      code.value = (cur['weather_code'] as num).toInt();
      temp.value = (cur['temperature_2m'] as num).toDouble();
      final t = DateTime.parse(cur['time'] as String);
      hour.value = t.hour + t.minute / 60;
      _at = DateTime.now();
    } catch (_) {}
  }
}
