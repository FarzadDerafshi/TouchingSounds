
import 'package:flutter/services.dart';

/// The few things Flutter has no ready answer for (MainActivity.kt).
class Native {
  static const _ch = MethodChannel('touchingsounds/native');

  /// Cookies of the sign-in page, HttpOnly ones included.
  static Future<String> cookies(String url) async =>
      await _ch.invokeMethod<String>('cookies', url) ?? '';
  static Future<String> timeZone() async =>
      await _ch.invokeMethod<String>('timeZone') ?? 'UTC';

  /// Media volume of this device, 0-100.
  static Future<int> volume() async => await _ch.invokeMethod<int>('volume') ?? 50;
  static Future<void> setVolume(int percent) => _ch.invokeMethod('setVolume', percent);

  /// Keeps Wi-Fi awake while the radio plays with the screen off.
  static Future<void> keepWifi(bool on) => _ch.invokeMethod('keepWifi', on);

  /// Posts to a speaker in setup mode over Wi-Fi, even though that network has no
  /// internet. Returns the HTTP status, or throws when it can't be reached.
  static Future<int> speakerPost(String path, String xml) async =>
      await _ch.invokeMethod<int>('speakerPost', {'path': path, 'xml': xml}) ?? 0;

  /// Saves a picture to the gallery; false where Android wants a permission for it.
  static Future<bool> savePicture(Uint8List bytes, String name, String mime) async =>
      await _ch.invokeMethod<bool>('savePicture', {'bytes': bytes, 'name': name, 'mime': mime}) ?? false;
}
