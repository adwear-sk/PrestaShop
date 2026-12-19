import { mkdirSync, writeFileSync } from 'node:fs';
import { closeDb, one, rows } from './db';
import { clearMails } from './mail';
import { FIXTURES_FILE, type Fixtures, type Buyable } from './fixtures';

// Finds the test data in this run's copy of the DB (never fixed ids: the local
// catalogue changes with every pull-prod and supplier sync) and empties the mailbox.

// Default combination (or the product itself) that a shopper can buy now.
const BUYABLE = `
  FROM ps_product_shop ps
  JOIN ps_product_lang pl ON pl.id_product = ps.id_product AND pl.id_shop = 1
   AND pl.id_lang = (SELECT value FROM ps_configuration WHERE name = 'PS_LANG_DEFAULT' AND id_shop IS NULL LIMIT 1)
  LEFT JOIN ps_product_attribute_shop pas ON pas.id_product = ps.id_product AND pas.id_shop = 1 AND pas.default_on = 1
  JOIN ps_stock_available sa ON sa.id_product = ps.id_product AND sa.id_shop = 1
   AND sa.id_product_attribute = IFNULL(pas.id_product_attribute, 0)
  JOIN ps_category c ON c.id_category = ps.id_category_default AND c.active = 1
  LEFT JOIN ps_adwear_anda_product st ON st.id_product = ps.id_product AND st.quantity_step > 1
  WHERE ps.id_shop = 1 AND ps.active = 1 AND ps.available_for_order = 1
    AND ps.visibility IN ('both', 'catalog') AND ps.price > 0`;

// Core semantics: a combination's minimal quantity replaces the product's (Cart.php), < 1 counts as 1.
const MINIMAL = 'GREATEST(IFNULL(pas.minimal_quantity, ps.minimal_quantity), 1)';

const COLUMNS = `SELECT ps.id_product AS idProduct, IFNULL(pas.id_product_attribute, 0) AS idProductAttribute,
  pl.name, sa.quantity, ${MINIMAL} AS minimal,
  IFNULL(st.quantity_step, 1) AS step`;

async function buyable(kind: string, where: string): Promise<Buyable> {
  const found = await rows<Buyable>(`${COLUMNS} ${BUYABLE} AND ${where} ORDER BY ps.id_product LIMIT 1`);
  if (!found[0]) throw new Error(`no ${kind} product in the e2e copy (${where})`);
  return Object.fromEntries(Object.entries(found[0]).map(([k, v]) => [k, typeof v === 'bigint' ? Number(v) : v])) as Buyable;
}

async function carrier(name: string): Promise<number> {
  return Number((await one<{ id: number }>(
    'SELECT id_carrier AS id FROM ps_carrier WHERE name = ? AND active = 1 AND deleted = 0', [name])).id);
}

async function configInt(name: string): Promise<number> {
  return Number((await one<{ value: string }>(
    'SELECT value FROM ps_configuration WHERE name = ? AND id_shop IS NULL LIMIT 1', [name])).value);
}

export default async function globalSetup(): Promise<void> {
  const fixtures: Fixtures = {
    simple: await buyable('simple',
      `${MINIMAL} = 1 AND st.id_product IS NULL AND sa.quantity >= 10`),
    plain: await buyable('without combinations',
      `NOT EXISTS (SELECT 1 FROM ps_product_attribute pa WHERE pa.id_product = ps.id_product)
       AND ${MINIMAL} = 1 AND st.id_product IS NULL AND sa.quantity >= 10`),
    moq: await buyable('MOQ',
      `${MINIMAL} > 1 AND st.id_product IS NULL AND sa.quantity >= 2 * ${MINIMAL}`),
    step: await buyable('step', 'st.id_product IS NOT NULL AND sa.quantity >= 3 * st.quantity_step'),
    facetCategory: await one(`
      SELECT c.id_category AS idCategory, cl.link_rewrite AS linkRewrite, COUNT(DISTINCT ps.id_product) AS products
      FROM ps_category c
      JOIN ps_category_lang cl ON cl.id_category = c.id_category AND cl.id_shop = 1
       AND cl.id_lang = (SELECT value FROM ps_configuration WHERE name = 'PS_LANG_DEFAULT' AND id_shop IS NULL LIMIT 1)
      JOIN ps_layered_category lc ON lc.id_category = c.id_category AND lc.controller = 'category' AND lc.id_shop = 1
      JOIN ps_category_product cp ON cp.id_category = c.id_category
      JOIN ps_product_shop ps ON ps.id_product = cp.id_product AND ps.id_shop = 1
       AND ps.active = 1 AND ps.visibility IN ('both', 'catalog')
      WHERE c.active = 1 AND c.level_depth = 2
      GROUP BY c.id_category, cl.link_rewrite ORDER BY products DESC LIMIT 1`),
    maxOrderId: Number((await one<{ m: number }>('SELECT IFNULL(MAX(id_order), 0) AS m FROM ps_orders')).m),
    carriers: { courier: await carrier('Kuriér'), pickup: await carrier('Osobný odber') },
    states: {
      wire: await configInt('PS_OS_BANKWIRE'),
      cod: await configInt('PS_OS_COD_VALIDATION'),
      quote: await configInt('ADWEAR_QUOTE_OS'),
      paid: await configInt('PS_OS_PAYMENT'),
    },
    merchantEmails: (await one<{ value: string }>(
      "SELECT value FROM ps_configuration WHERE name = 'MA_MERCHANT_ORDER_EMAILS' AND id_shop IS NULL LIMIT 1"))
      .value.split(/[\s,;]+/).filter(Boolean),
  };
  await closeDb();
  await clearMails();
  mkdirSync('.state', { recursive: true });
  writeFileSync(FIXTURES_FILE, JSON.stringify(fixtures, null, 2));
  console.log(`fixtures: simple #${fixtures.simple.idProduct}, plain #${fixtures.plain.idProduct}, MOQ #${fixtures.moq.idProduct} (min ${fixtures.moq.minimal}),`
    + ` step #${fixtures.step.idProduct} (step ${fixtures.step.step}), facets in category #${fixtures.facetCategory.idCategory}`);
}
