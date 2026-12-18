import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/models.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  ApiException(this.message, [this.statusCode]);

  @override
  String toString() => message;
}

class ApiService {
  String baseUrl;
  String? token;
  String? refreshToken;

  /// Called when tokens rotate so AppState can persist them to storage.
  Future<void> Function(String accessToken, String refreshToken)? onTokensUpdated;

  /// Called when refresh fails and session must be cleared.
  Future<void> Function()? onSessionExpired;

  Future<bool>? _refreshInFlight;

  ApiService({String? baseUrl, this.token, this.refreshToken})
      : baseUrl = baseUrl ?? defaultTailscaleUrl;

  static const String defaultTailscaleUrl =
      'https://omer-monster.tail96a913.ts.net:8443';

  static const Duration _defaultTimeout = Duration(seconds: 18);
  static const Duration _aiTimeout = Duration(seconds: 60);

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null && token!.isNotEmpty) 'Authorization': 'Bearer $token',
      };

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<http.Response> _send(
    Future<http.Response> Function() requestFn, {
    Duration timeout = _defaultTimeout,
    bool allowRefresh = true,
  }) async {
    http.Response res;
    try {
      res = await requestFn().timeout(timeout);
    } on TimeoutException {
      throw ApiException('Sunucu yanıt vermedi (zaman aşımı). Bağlantınızı kontrol edin.');
    } on SocketException {
      throw ApiException('Sunucuya bağlanılamadı. İnternet veya sunucu adresini kontrol edin.');
    } on http.ClientException {
      throw ApiException('Ağ bağlantısı kesildi. Lütfen tekrar deneyin.');
    }

    if (res.statusCode == 401 &&
        allowRefresh &&
        refreshToken != null &&
        refreshToken!.isNotEmpty) {
      final ok = await _tryRefresh();
      if (ok) {
        return _send(requestFn, timeout: timeout, allowRefresh: false);
      }
      await onSessionExpired?.call();
    }
    return res;
  }

  Future<bool> _tryRefresh() {
    _refreshInFlight ??= _executeRefresh().whenComplete(() {
      _refreshInFlight = null;
    });
    return _refreshInFlight!;
  }

  Future<bool> _executeRefresh() async {
    final rt = refreshToken;
    if (rt == null || rt.isEmpty) return false;
    try {
      final res = await http
          .post(
            _uri('/api/auth/refresh'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'refreshToken': rt}),
          )
          .timeout(_defaultTimeout);
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final newAccess = data['token'] as String?;
        final newRefresh = data['refreshToken'] as String?;
        if (newAccess != null && newRefresh != null) {
          token = newAccess;
          refreshToken = newRefresh;
          await onTokensUpdated?.call(newAccess, newRefresh);
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  dynamic _handleResponse(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (res.body.isEmpty) return null;
      return jsonDecode(res.body);
    }
    String msg = 'Sunucu hatası (${res.statusCode})';
    try {
      final err = jsonDecode(res.body);
      if (err is Map && err['message'] != null) {
        msg = err['message'].toString();
      }
    } catch (_) {}
    throw ApiException(msg, res.statusCode);
  }

  Future<bool> checkHealth(String url) async {
    try {
      final clean = url.trim().replaceAll(RegExp(r'/+$'), '');
      final res = await http
          .get(Uri.parse('$clean/api/health'))
          .timeout(const Duration(seconds: 6));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<({String token, String refreshToken, UserProfile user})> register(
      String name, String email, String password) async {
    final res = await _send(
      () => http.post(
        _uri('/api/auth/register'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': name,
          'email': email,
          'password': password,
          'timeZoneId': 'Europe/Istanbul',
        }),
      ),
      allowRefresh: false,
    );
    final data = _handleResponse(res) as Map<String, dynamic>;
    return (
      token: data['token'] as String,
      refreshToken: (data['refreshToken'] ?? '') as String,
      user: UserProfile.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  Future<({String token, String refreshToken, UserProfile user})> login(
      String email, String password) async {
    final res = await _send(
      () => http.post(
        _uri('/api/auth/login'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}),
      ),
      allowRefresh: false,
    );
    final data = _handleResponse(res) as Map<String, dynamic>;
    return (
      token: data['token'] as String,
      refreshToken: (data['refreshToken'] ?? '') as String,
      user: UserProfile.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  Future<void> logout() async {
    if (token == null || token!.isEmpty) return;
    try {
      await _send(
        () => http.post(
          _uri('/api/auth/logout'),
          headers: _headers,
          body: jsonEncode({'refreshToken': refreshToken ?? ''}),
        ),
        allowRefresh: false,
        timeout: const Duration(seconds: 6),
      );
    } catch (_) {}
  }

  Future<({String token, String refreshToken, String message})> changePassword(
      String currentPassword, String newPassword) async {
    final res = await _send(
      () => http.post(
        _uri('/api/auth/change-password'),
        headers: _headers,
        body: jsonEncode({
          'currentPassword': currentPassword,
          'newPassword': newPassword,
        }),
      ),
    );
    final data = _handleResponse(res) as Map<String, dynamic>;
    return (
      token: data['token'] as String,
      refreshToken: data['refreshToken'] as String,
      message: data['message']?.toString() ?? 'Şifreniz güncellendi.',
    );
  }

  Future<UserProfile> getProfile() async {
    final res = await _send(() => http.get(_uri('/api/profile'), headers: _headers));
    return UserProfile.fromJson(_handleResponse(res) as Map<String, dynamic>);
  }

  Future<UserProfile> completeOnboarding(Map<String, dynamic> body) async {
    final res = await _send(
      () => http.post(
        _uri('/api/profile/onboarding'),
        headers: _headers,
        body: jsonEncode(body),
      ),
    );
    return UserProfile.fromJson(_handleResponse(res) as Map<String, dynamic>);
  }

  Future<UserProfile> updateProfile(Map<String, dynamic> body) async {
    final res = await _send(
      () => http.put(
        _uri('/api/profile'),
        headers: _headers,
        body: jsonEncode(body),
      ),
    );
    return UserProfile.fromJson(_handleResponse(res) as Map<String, dynamic>);
  }

  Future<List<HabitTask>> getTasks() async {
    final res = await _send(() => http.get(_uri('/api/tasks'), headers: _headers));
    final list = _handleResponse(res) as List;
    return list.map((e) => HabitTask.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<HabitTask> createTask(Map<String, dynamic> body) async {
    final res = await _send(
      () => http.post(_uri('/api/tasks'), headers: _headers, body: jsonEncode(body)),
    );
    return HabitTask.fromJson(_handleResponse(res) as Map<String, dynamic>);
  }

  Future<HabitTask> updateTask(String id, Map<String, dynamic> body) async {
    final res = await _send(
      () => http.put(_uri('/api/tasks/$id'), headers: _headers, body: jsonEncode(body)),
    );
    return HabitTask.fromJson(_handleResponse(res) as Map<String, dynamic>);
  }

  Future<void> deleteTask(String id) async {
    final res = await _send(() => http.delete(_uri('/api/tasks/$id'), headers: _headers));
    _handleResponse(res);
  }

  Future<ToggleTaskResult> toggleTask(String id) async {
    final res = await _send(() => http.post(_uri('/api/tasks/$id/toggle'), headers: _headers));
    return ToggleTaskResult.fromJson(_handleResponse(res) as Map<String, dynamic>);
  }

  /// Idempotent completion for notification/alarm 'Yaptım' buttons.
  Future<ToggleTaskResult> completeTask(String id) async {
    final res = await _send(() => http.post(_uri('/api/tasks/$id/complete'), headers: _headers));
    if (res.statusCode == 404) {
      return toggleTask(id);
    }
    return ToggleTaskResult.fromJson(_handleResponse(res) as Map<String, dynamic>);
  }

  Future<({List<ChatMessageItem> messages, List<ProgramProposal> proposals})>
      getChatHistory() async {
    final res = await _send(() => http.get(_uri('/api/ai/chat'), headers: _headers));
    final data = _handleResponse(res) as Map<String, dynamic>;
    final msgs = (data['messages'] as List? ?? [])
        .map((e) => ChatMessageItem.fromJson(e as Map<String, dynamic>))
        .toList();
    final props = (data['proposals'] as List? ?? [])
        .map((e) => ProgramProposal.fromJson(e as Map<String, dynamic>))
        .toList();
    return (messages: msgs, proposals: props);
  }

  Future<IngredientSuggestionBundle> suggestIngredients(
      {String budgetLevel = 'dengeli'}) async {
    final res = await _send(
      () => http.post(
        _uri('/api/ai/suggest-ingredients'),
        headers: _headers,
        body: jsonEncode({'budgetLevel': budgetLevel}),
      ),
    );
    return IngredientSuggestionBundle.fromJson(
        _handleResponse(res) as Map<String, dynamic>);
  }

  Future<CoachTurnResult> sendCoachMessage(
    String message, {
    String? hintMode,
    List<String>? approvedIngredients,
    String? budgetLevel,
  }) async {
    final res = await _send(
      () => http.post(
        _uri('/api/ai/coach'),
        headers: _headers,
        body: jsonEncode({
          'message': message,
          'hintMode': ?hintMode,
          'approvedIngredients': ?approvedIngredients,
          'budgetLevel': ?budgetLevel,
        }),
      ),
      timeout: _aiTimeout,
    );
    if (res.statusCode == 404) {
      // Fallback if backend hasn't been restarted yet
      final legacy = await sendChatMessage(message);
      return CoachTurnResult(
        userMessage: legacy.userMessage,
        assistantMessage: legacy.assistantMessage,
        intent: 'chat',
        tasksChanged: false,
        replaceSuggested: false,
        isOfflineFallback: legacy.isOfflineFallback,
        latencyMs: 0,
      );
    }
    return CoachTurnResult.fromJson(_handleResponse(res) as Map<String, dynamic>);
  }

  Future<({ChatMessageItem userMessage, ChatMessageItem assistantMessage, bool isOfflineFallback})>
      sendChatMessage(String message) async {
    final res = await _send(
      () => http.post(
        _uri('/api/ai/chat'),
        headers: _headers,
        body: jsonEncode({'message': message}),
      ),
      timeout: _aiTimeout,
    );
    final data = _handleResponse(res) as Map<String, dynamic>;
    return (
      userMessage: ChatMessageItem.fromJson(data['userMessage'] as Map<String, dynamic>),
      assistantMessage:
          ChatMessageItem.fromJson(data['assistantMessage'] as Map<String, dynamic>),
      isOfflineFallback: data['isOfflineFallback'] == true,
    );
  }

  Future<void> clearChatHistory() async {
    final res = await _send(() => http.delete(_uri('/api/ai/chat'), headers: _headers));
    _handleResponse(res);
  }

  Future<
      ({
        ChatMessageItem assistantMessage,
        ProgramProposal proposal,
        AppNotificationItem notification,
      })> generateProgram(String prompt, String programType) async {
    final res = await _send(
      () => http.post(
        _uri('/api/ai/generate-program'),
        headers: _headers,
        body: jsonEncode({'prompt': prompt, 'programType': programType}),
      ),
      timeout: _aiTimeout,
    );
    final data = _handleResponse(res) as Map<String, dynamic>;
    return (
      assistantMessage: ChatMessageItem.fromJson(
          data['assistantMessage'] as Map<String, dynamic>),
      proposal: ProgramProposal.fromJson(data['proposal'] as Map<String, dynamic>),
      notification: AppNotificationItem.fromJson(
          data['notification'] as Map<String, dynamic>),
    );
  }

  Future<({ProgramProposal proposal, List<HabitTask> createdTasks})> approveProposal(
    String proposalId, {
    bool replaceExisting = false,
    List<int>? selectedIndices,
  }) async {
    final res = await _send(
      () => http.post(
        _uri('/api/ai/proposals/$proposalId/approve'),
        headers: _headers,
        body: jsonEncode({
          'replaceExisting': replaceExisting,
          'selectedIndices': ?selectedIndices,
        }),
      ),
    );
    final data = _handleResponse(res) as Map<String, dynamic>;
    return (
      proposal: ProgramProposal.fromJson(data['proposal'] as Map<String, dynamic>),
      createdTasks: (data['createdTasks'] as List? ?? [])
          .map((e) => HabitTask.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<ProgramProposal> rejectProposal(String proposalId) async {
    final res = await _send(
      () => http.post(_uri('/api/ai/proposals/$proposalId/reject'), headers: _headers),
    );
    return ProgramProposal.fromJson(_handleResponse(res) as Map<String, dynamic>);
  }

  Future<({String comment, bool isOfflineFallback})> getHealthComment() async {
    final res = await _send(
      () => http.post(_uri('/api/ai/health-comment'), headers: _headers),
      timeout: _aiTimeout,
    );
    final data = _handleResponse(res) as Map<String, dynamic>;
    return (
      comment: data['comment']?.toString() ?? '',
      isOfflineFallback: data['isOfflineFallback'] == true,
    );
  }

  Future<StatsData> getStats() async {
    final res = await _send(() => http.get(_uri('/api/stats'), headers: _headers));
    return StatsData.fromJson(_handleResponse(res) as Map<String, dynamic>);
  }

  Future<List<AppNotificationItem>> getNotifications() async {
    final res = await _send(() => http.get(_uri('/api/notifications'), headers: _headers));
    final list = _handleResponse(res) as List;
    return list
        .map((e) => AppNotificationItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> markNotificationRead(String id) async {
    final res = await _send(
        () => http.post(_uri('/api/notifications/$id/read'), headers: _headers));
    _handleResponse(res);
  }

  Future<void> markAllNotificationsRead() async {
    final res = await _send(
        () => http.post(_uri('/api/notifications/read-all'), headers: _headers));
    _handleResponse(res);
  }

  Future<void> deleteNotification(String id) async {
    final res = await _send(
        () => http.delete(_uri('/api/notifications/$id'), headers: _headers));
    _handleResponse(res);
  }
}
