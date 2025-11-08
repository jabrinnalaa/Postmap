import 'dart:convert';
import 'package:http/http.dart' as http;

class PaymentService {
  static const String stripePublishableKey =
      "pk_test_51QxqPqJkt6kLFIzLAInlD9T33H3dolSsGyepZnoMYDCR2HBOKNjQIvSRBOMONJgCH95aXd7TiCrzJKXptQb6RmOt00ffa8MF2I";

  static const String _firebaseFunctionUrl =
      "https://us-central1-postmap-2ed9a.cloudfunctions.net/createPaymentIntent";

  static Future<Map<String, dynamic>> createStripePaymentIntent({
    required String orderId,
    required double amount,
    required String currency,
  }) async {
    final response = await http.post(
      Uri.parse(_firebaseFunctionUrl),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({
        "amount": amount,
        "currency": currency,
        "orderId": orderId,
      }),
    );

    if (response.statusCode != 200) {
      throw Exception("Firebase function error: ${response.body}");
    }

    final data = jsonDecode(response.body);
    return {"clientSecret": data["clientSecret"]};
  }

  static const String _clientId = "YOUR_PAYPAL_SANDBOX_CLIENT_ID";
  static const String _secret = "YOUR_PAYPAL_SANDBOX_SECRET";
  static const String _paypalBaseUrl = "https://api-m.sandbox.paypal.com";

  static Future<String> _getAccessToken() async {
    final response = await http.post(
      Uri.parse("$_paypalBaseUrl/v1/oauth2/token"),
      headers: {
        "Authorization":
        "Basic ${base64Encode(utf8.encode("$_clientId:$_secret"))}",
      },
      body: {"grant_type": "client_credentials"},
    );

    if (response.statusCode != 200) {
      throw Exception("PayPal token error: ${response.body}");
    }

    return jsonDecode(response.body)['access_token'];
  }

  static Future<Map<String, dynamic>> createPayPalOrder({
    required String orderId,
    required double amount,
    required String currency,
  }) async {
    final token = await _getAccessToken();

    final response = await http.post(
      Uri.parse("$_paypalBaseUrl/v2/checkout/orders"),
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer $token",
      },
      body: jsonEncode({
        "intent": "CAPTURE",
        "purchase_units": [
          {
            "reference_id": orderId,
            "amount": {
              "currency_code": currency.toUpperCase(),
              "value": amount.toStringAsFixed(2),
            },
          }
        ],
        "application_context": {
          "brand_name": "PostMap Delivery",
          "return_url": "https://example.com/return",
          "cancel_url": "https://example.com/cancel",
        },
      }),
    );

    if (response.statusCode != 201) {
      throw Exception("PayPal create error: ${response.body}");
    }

    final data = jsonDecode(response.body);
    final approvalUrl = (data['links'] as List)
        .firstWhere((l) => l['rel'] == 'approve')['href'];

    return {
      'orderId': data['id'],
      'approvalUrl': approvalUrl,
    };
  }

  static Future<Map<String, dynamic>> capturePayPalOrder({
    required String orderId,
    required String paypalOrderId,
  }) async {
    final token = await _getAccessToken();

    final response = await http.post(
      Uri.parse("$_paypalBaseUrl/v2/checkout/orders/$paypalOrderId/capture"),
      headers: {
        "Content-Type": "application/json",
        "Authorization": "Bearer $token",
      },
    );

    if (response.statusCode != 201) {
      throw Exception("PayPal capture error: ${response.body}");
    }

    return jsonDecode(response.body);
  }
}
