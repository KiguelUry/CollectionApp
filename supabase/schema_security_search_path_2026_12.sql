-- Advisor 2026-12-21 : search_path mutable sur helpers groupe.
alter function public._group_mod_action_bucket(text) set search_path = public;
alter function public._group_changed_summary(text, text, integer, jsonb) set search_path = public;
