import 'package:supabase_flutter/supabase_flutter.dart';

/// `true` seulement si [Supabase.initialize] a déjà tourné.
bool get supabaseClientReady {
  try {
    Supabase.instance.client;
    return true;
  } catch (_) {
    return false;
  }
}
