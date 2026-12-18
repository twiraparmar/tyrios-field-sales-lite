import 'package:flutter/services.dart';

class AppConfig {
  const AppConfig(this.baseUrl, this.failureRate);
  final String baseUrl;
  final double failureRate;
  factory AppConfig.current() {
    const failureSetting = String.fromEnvironment(
      'MOCK_FAILURE_RATE',
      defaultValue: '0.1',
    );
    return AppConfig(
      appFlavor == 'prod'
          ? 'https://api.tyrios.test'
          : 'https://dev-api.tyrios.test',
      double.tryParse(failureSetting) ?? .1,
    );
  }
}
