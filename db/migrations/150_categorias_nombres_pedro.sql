-- 150: nombres de categorías revisados con Pedro (audio 2026-11-24). Solo cambia fcNombre; los códigos se mantienen.
-- Idempotente: vuelve a poner el mismo nombre si ya se aplicó.
UPDATE categoria SET fcNombre = 'Hidrosanitario', fdModificado = NOW()
 WHERE fcCodigo = 'hidrosanitario' AND BINARY fcNombre <> BINARY 'Hidrosanitario';
UPDATE categoria SET fcNombre = 'Rótulos publicitarios de gran formato', fdModificado = NOW()
 WHERE fcCodigo = 'Rotulo_Publicitario_Gran_Form' AND fcNombre <> 'Rótulos publicitarios de gran formato';
UPDATE categoria SET fcNombre = 'Mantenimiento de Extractores', fdModificado = NOW()
 WHERE fcCodigo = 'Estractores' AND fcNombre <> 'Mantenimiento de Extractores';
UPDATE categoria SET fcNombre = 'Tableros y Paneles Eléctricos', fdModificado = NOW()
 WHERE fcCodigo = 'Tablero_y_Paneles_Electricos' AND fcNombre <> 'Tableros y Paneles Eléctricos';
