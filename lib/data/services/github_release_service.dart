import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/app_update.dart';

class GitHubReleaseService {
  GitHubReleaseService({
    this.client,
    this.timeout = const Duration(seconds: 20),
  });

  final http.Client? client;
  final Duration timeout;

  Future<AppRelease?> latest() async {
    final connection = client ?? http.Client();
    try {
      final response = await connection
          .get(
            Uri.https(
              'api.github.com',
              '/repos/$updateRepository/releases/latest',
            ),
            headers: {
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2026-03-10',
              'User-Agent': 'Where-My-Money',
            },
          )
          .timeout(timeout);
      if (response.statusCode == 404) return null;
      if (response.statusCode == 429 ||
          (response.statusCode == 403 &&
              response.headers['x-ratelimit-remaining'] == '0')) {
        throw const AppUpdateException('检查次数过多，请稍后重试');
      }
      if (response.statusCode != 200) {
        throw const AppUpdateException('无法获取版本信息，请稍后重试或查看 Release 页面');
      }
      try {
        return AppRelease.fromJson(
          jsonDecode(response.body) as Map<String, dynamic>,
        );
      } on Object {
        throw const AppUpdateException('发布版本信息无效，请查看 Release 页面');
      }
    } on TimeoutException {
      throw const AppUpdateException('检查更新超时，请检查网络后重试');
    } on http.ClientException {
      throw const AppUpdateException('无法连接 GitHub，请检查网络后重试');
    } finally {
      if (client == null) connection.close();
    }
  }
}
