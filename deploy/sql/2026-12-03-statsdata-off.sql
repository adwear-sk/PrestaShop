-- Visitor statistics off (legal-cookies, 2026-12-03). statsdata logged every guest's IP, referrer and pages
-- (ps_connections, ps_connections_source, ps_connections_page) although the cookie policy says visit statistics
-- are off; that use of the cookie's guest id would need consent. ps_module.active = 0 did not stop it: hooks run while the module has a
-- ps_module_shop row. Removing that row is what Modules > Disable does, so the module and its hooks stay and the
-- BO "Enable" button brings it back. statsdata also created the ps_guest row for anonymous visitors, so their
-- carts now keep id_guest 0 until login or the checkout's guest account (core then creates the guest). Nothing
-- that reads it is in use: product comments are customers-only, no product has a file customization field.
DELETE ms FROM ps_module_shop ms
JOIN ps_module m ON m.id_module = ms.id_module
WHERE m.name = 'statsdata';
