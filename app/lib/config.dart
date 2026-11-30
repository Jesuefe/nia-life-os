/// Base URL of the Nia API on the VPS. Override at build time:
///   flutter build apk --dart-define=NIA_API=https://api.yourdomain.com
const String kNiaApi = String.fromEnvironment('NIA_API', defaultValue: 'https://nia-api.viarnex.com');

/// Free Groq key baked in at build time (GitHub secret NIA_GROQ_KEY), so Nia works with no setup.
const String kBuiltInGroqKey = String.fromEnvironment('NIA_GROQ_KEY');
