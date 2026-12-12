import 'ai_provider_type.dart';

class AiConfig {
  final AiProviderType providerType;
  final String? apiKey;
  final String? baseUrl; // Needed for DeepSeek/Custom models
  final String? modelName; // e.g. "deepseek-chat" or "gpt-4o"

  AiConfig({
    required this.providerType,
    this.apiKey,
    this.baseUrl,
    this.modelName,
  });

  /// Returns true when configured against a local loopback OpenAI-compatible
  /// server (e.g. Ollama / LM Studio) where an API key is optional.
  bool get isLocalLoopbackEndpoint {
    if (providerType != AiProviderType.openAiCompatible) return false;
    final raw = baseUrl?.trim() ?? '';
    if (raw.isEmpty) return false;
    final uri = Uri.tryParse(raw);
    final host = uri?.host.toLowerCase() ?? '';
    return host == 'localhost' || host == '127.0.0.1' || host == '::1';
  }

  /// Whether this provider configuration requires a non-empty API key.
  bool get requiresApiKey =>
      providerType != AiProviderType.none && !isLocalLoopbackEndpoint;
}
