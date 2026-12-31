-- The "Norkelp Affixes" app on Portal-X: its table, and how the site shows it. Run once per database; running it again
-- changes nothing. Its rows come from the game (Project > Tools > Push affixes to killgorack.com).
-- Only an administrator sees it: set the app's read permission to open it to everyone.

CREATE TABLE IF NOT EXISTS norkelp_affixes (
  ID int(11) NOT NULL AUTO_INCREMENT,
  kind varchar(16) NOT NULL,
  name varchar(64) NOT NULL,
  stat varchar(64) NOT NULL,
  min_roll float NOT NULL,
  max_roll float NOT NULL,
  max_level int(11) DEFAULT NULL,
  bespoke_max float DEFAULT NULL,
  bespoke_level int(11) DEFAULT NULL,
  PRIMARY KEY (ID)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

INSERT INTO app (ap_name, ap_enable, ap_var, ap_type, ap_landing, ap_category, ap_link, ap_navii, ap_naviii, ap_order_by, ap_row_link, ap_blurb)
SELECT 'Norkelp Affixes', 1, 'norkelp_affixes',
       (SELECT ID FROM opt WHERE opt_field = 'ap_type' AND opt_option = 'Table / Join' LIMIT 1),
       (SELECT ID FROM opt WHERE opt_field = 'ap_landing' AND opt_option = 'lst' LIMIT 1),
       (SELECT ID FROM opt WHERE opt_field = 'ap_category' AND opt_option = 'Hobbies' LIMIT 1),
       '', 1, 1, 'ORDER BY norkelp_affixes.ID', '', ''
FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM app WHERE ap_var = 'norkelp_affixes');

INSERT INTO fld (fld_app, fld_human, fld_column, fld_enable, fld_type, fld_pdotype, fld_length, fld_precision, fld_pass,
                 fld_opt_table, fld_opt_column, fld_icon_set, fld_regex, fld_uom, fld_placeholder, fld_link,
                 fld_index, fld_detail, fld_form, fld_order, fld_title)
SELECT a.ID, f.human, f.col, 1, f.type, f.pdo, f.len, f.prec, '0', '', '', '', '', '', '', 0, 1, 1, 1, f.pos, f.title
FROM app a JOIN (
            SELECT 'Kind' human, 'kind' col, 'VAR_STRING' type, 2 pdo, '64' len, '0' prec, 1 pos, 0 title
  UNION ALL SELECT 'Name', 'name', 'VAR_STRING', 2, '256', '0', 2, 1
  UNION ALL SELECT 'Stat', 'stat', 'VAR_STRING', 2, '256', '0', 3, 0
  UNION ALL SELECT 'Min', 'min_roll', 'FLOAT', 2, '12', '31', 4, 0
  UNION ALL SELECT 'Max', 'max_roll', 'FLOAT', 2, '12', '31', 5, 0
  UNION ALL SELECT 'At level', 'max_level', 'LONG', 1, '11', '0', 6, 0
  UNION ALL SELECT 'Bespoke max', 'bespoke_max', 'FLOAT', 2, '12', '31', 7, 0
  UNION ALL SELECT 'Bespoke level', 'bespoke_level', 'LONG', 1, '11', '0', 8, 0
) f
WHERE a.ap_var = 'norkelp_affixes' AND NOT EXISTS (SELECT 1 FROM fld x WHERE x.fld_app = a.ID);
