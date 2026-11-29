-- Security fix: remove "always true" write policies and lock down
-- SECURITY DEFINER write functions.
--
-- All writes to these tables are made by the stock-analysis edge function,
-- which uses the service role key. The service role bypasses RLS, so these
-- changes do not affect the app; they only stop anonymous / arbitrary users
-- from writing or poisoning shared data through the public API.

-- 1) analysis_results: public read is fine (market data), but anyone could
--    insert or update rows via `WITH CHECK (true)` / `USING (true)`.
DROP POLICY IF EXISTS "System can insert analysis results" ON public.analysis_results;
DROP POLICY IF EXISTS "System can update analysis results" ON public.analysis_results;

-- 2) cache: global entries (user_id IS NULL) could be inserted, updated and
--    deleted by anyone. Users may now only write their own rows; global
--    entries are written by the service role only.
DROP POLICY IF EXISTS "Users can insert their own cache entries" ON public.cache;
DROP POLICY IF EXISTS "Users can update accessible cache entries" ON public.cache;
DROP POLICY IF EXISTS "Users can delete accessible cache entries" ON public.cache;

CREATE POLICY "Users can insert their own cache entries"
ON public.cache
FOR INSERT
TO authenticated
WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update their own cache entries"
ON public.cache
FOR UPDATE
TO authenticated
USING (auth.uid() = user_id)
WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can delete their own cache entries"
ON public.cache
FOR DELETE
TO authenticated
USING (auth.uid() = user_id);

-- 3) SECURITY DEFINER functions that write to the cache were callable by
--    anyone over RPC (EXECUTE is granted to PUBLIC by default), which
--    bypasses RLS entirely. Restrict them to the service role.
REVOKE EXECUTE ON FUNCTION public.save_analysis_cache(text, jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.save_analysis_cache(text, jsonb) TO service_role;

REVOKE EXECUTE ON FUNCTION public.cleanup_expired_cache() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_expired_cache() TO service_role;
