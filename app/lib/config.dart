/// Base URL of the Nia API on the VPS. Override at build time:
///   flutter build apk --dart-define=NIA_API=https://api.yourdomain.com
const String kNiaApi = String.fromEnvironment('NIA_API', defaultValue: 'https://nia-api.viarnex.com');
