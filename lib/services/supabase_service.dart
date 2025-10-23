import 'package:supabase_flutter/supabase_flutter.dart';

class SupaService {
  static final SupabaseClient client = Supabase.instance.client;
  static SupabaseClient get supa => client;

  static Future<void> init({
    required String supabaseUrl,
    required String supabaseAnonKey,
  }) async {
    await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  }
}
