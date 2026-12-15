-- "Odcisk" zawartości bazy: liczba wierszy i suma kontrolna MD5 każdej tabeli
-- oraz najważniejszych obiektów (role, uprawnienia, polityki RLS, wyzwalacze).
-- Dwa identyczne odciski = identyczna zawartość bazy.
SELECT 'pacjenci' AS obiekt, count(*) AS liczba,
       md5(coalesce(string_agg(t::text, '|' ORDER BY id), '')) AS md5 FROM pacjenci t
UNION ALL
SELECT 'lekarze', count(*), md5(coalesce(string_agg(t::text, '|' ORDER BY id), '')) FROM lekarze t
UNION ALL
SELECT 'wizyty',  count(*), md5(coalesce(string_agg(t::text, '|' ORDER BY id), '')) FROM wizyty t
UNION ALL
SELECT 'recepty', count(*), md5(coalesce(string_agg(t::text, '|' ORDER BY id), '')) FROM recepty t
UNION ALL
SELECT 'audyt',   count(*), md5(coalesce(string_agg(t::text, '|' ORDER BY id), '')) FROM audyt t
UNION ALL
SELECT 'role', count(*),
       md5(string_agg(format('%s:%s:%s:%s:%s', rolname, rolcanlogin, rolreplication,
                             rolbypassrls, rolvaliduntil), ',' ORDER BY rolname))
FROM pg_roles WHERE rolname !~ '^pg_'
UNION ALL
SELECT 'czlonkostwo', count(*),
       md5(string_agg(format('%s>%s:%s', r.rolname, m.rolname, am.admin_option), ',' ORDER BY r.rolname, m.rolname))
FROM pg_auth_members am JOIN pg_roles r ON r.oid = am.roleid JOIN pg_roles m ON m.oid = am.member
WHERE m.rolname !~ '^pg_'
UNION ALL
SELECT 'uprawnienia', count(*),
       md5(string_agg(format('%s:%s:%s:%s', grantee, table_name, column_name, privilege_type), ','
                      ORDER BY grantee, table_name, column_name, privilege_type))
FROM information_schema.column_privileges WHERE table_schema = 'public'
UNION ALL
SELECT 'polityki_rls', count(*),
       md5(string_agg(format('%s:%s:%s:%s', tablename, policyname, roles, qual), ',' ORDER BY tablename, policyname))
FROM pg_policies WHERE schemaname = 'public'
UNION ALL
SELECT 'wyzwalacze', count(*),
       md5(string_agg(format('%s:%s:%s', event_object_table, trigger_name, event_manipulation), ','
                      ORDER BY event_object_table, trigger_name, event_manipulation))
FROM information_schema.triggers WHERE trigger_schema = 'public'
UNION ALL
SELECT 'indeksy', count(*),
       md5(string_agg(indexdef, ',' ORDER BY indexname))
FROM pg_indexes WHERE schemaname = 'public';
