-- PrestaShop 9.2.2 (sec-deps-2026-11): the release has no core SQL upgrade, so only the recorded DB version moves.
UPDATE ps_configuration SET value = '9.2.2', date_upd = NOW()
WHERE name = 'PS_VERSION_DB' AND value COLLATE utf8mb4_bin = '9.2.1';
