// lib/services/config_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class ConfigService {
  static final ConfigService _instance = ConfigService._internal();
  factory ConfigService() => _instance;
  ConfigService._internal();

  static Map<String, dynamic> _cache = {};
  static DateTime? _lastFetched;

  static const Duration _cacheExpiry = Duration(minutes: 5);

  static Future<double> getPlatformFeePercent() async {
    final config = await _getAppConfig();
    return (config['platform_fee'] as num?)?.toDouble() ?? 10.0; // Default: 10%
  }

  static Future<String> getSafetyText() async {
    final config = await _getAppConfig();
    return config['safety_text'] as String? ?? "Stay safe! Share your location with trusted contacts.";
  }

  static Future<Map<String, String>> getNotificationTemplates() async {
    final config = await _getAppConfig();
    final templates = config['notification_templates'] as Map<String, dynamic>? ?? {};
    return templates.map((key, value) => MapEntry(key, value.toString()));
  }

  static Future<Map<String, dynamic>> _getAppConfig() async {
    // Check cache validity
    if (_cache.isNotEmpty &&
        _lastFetched != null &&
        DateTime.now().difference(_lastFetched!) < _cacheExpiry) {
      return _cache;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('app_config')
          .doc('main')
          .get(const GetOptions(source: Source.serverAndCache));

      if (doc.exists) {
        _cache = doc.data()!;
        _lastFetched = DateTime.now();
        return _cache;
      } else {
        _cache = {
          'platform_fee': 10.0,
          'safety_text': 'Default safety message.',
          'notification_templates': {
            'order_assigned': 'Your order has been accepted!',
            'payment_success': 'Payment of \$\${amount} processed.',
          }
        };
        return _cache;
      }
    } catch (e) {
      print('⚠ConfigService error: $e');
      return {
        'platform_fee': 10.0,
        'safety_text': 'Safety guidelines loading...',
        'notification_templates': {},
      };
    }
  }

  static void clearCache() {
    _cache = {};
    _lastFetched = null;
  }
}