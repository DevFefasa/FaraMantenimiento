-- 104_ubicaciones_activos_sucursales.sql
-- Ubicaciones y activos base para cada sucursal real, según su tipo:
--   TIENDA (venta al detalle): Guadalupe, 105, San Lorenzo, Tegucigalpa, Salida a la Lima, Aceros Faraj
--   PLANTA: Planta CA5, Planta CMY, Planta SCY
--   CASA: Omoa casa presidencia, SPS casa presidencia
-- Códigos: ubicación = <sucursal>_<clave>; activo = <sucursal>-<clave>.
-- Idempotente: INSERT IGNORE por fcCodigo (únicos). No modifica registros existentes.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/104_ubicaciones_activos_sucursales.sql

DROP TEMPORARY TABLE IF EXISTS tmp_suc_tipo;
CREATE TEMPORARY TABLE tmp_suc_tipo (fcSucursal VARCHAR(30) PRIMARY KEY, fcTipo VARCHAR(10));
INSERT INTO tmp_suc_tipo VALUES
  ('GUADALUPE','TIENDA'), ('S105','TIENDA'), ('SAN_LORENZO','TIENDA'), ('TEGUCIGALPA','TIENDA'),
  ('SALIDA_LA_LIMA','TIENDA'), ('ACEROS_FARAJ','TIENDA'),
  ('PLANTA_CA5','PLANTA'), ('PLANTA_CMY','PLANTA'), ('PLANTA_SCY','PLANTA'),
  ('OMOA_CASA_PRES','CASA'), ('SPS_CASA_PRES','CASA');

DROP TEMPORARY TABLE IF EXISTS tmp_ubic;
CREATE TEMPORARY TABLE tmp_ubic (fcTipo VARCHAR(10), fcClave VARCHAR(15), fcNombre VARCHAR(100));
INSERT INTO tmp_ubic VALUES
  ('TIENDA','CAJA','Caja'), ('TIENDA','RECEPCION','Recepción'), ('TIENDA','NEGOCIOS','Negocios'),
  ('TIENDA','PASILLOS','Pasillos'), ('TIENDA','ETIQUETAS','Etiquetas'), ('TIENDA','SALA_VENTAS','Sala de ventas'),
  ('TIENDA','BODEGA','Bodega'), ('TIENDA','BANOS','Baños'), ('TIENDA','PARQUEO','Parqueo'),
  ('TIENDA','OFICINA','Oficina administrativa'),
  ('PLANTA','ZONA_CARGA','Zona de carga'), ('PLANTA','BODEGA','Bodega general'), ('PLANTA','ESTIBAS','Estibas'),
  ('PLANTA','PRODUCCION','Área de producción'), ('PLANTA','PATIO','Patio de maniobras'), ('PLANTA','TALLER','Taller'),
  ('PLANTA','OFICINAS','Oficinas'), ('PLANTA','BANOS','Baños'), ('PLANTA','CASETA','Caseta de seguridad'),
  ('CASA','SALA','Sala'), ('CASA','COCINA','Cocina'), ('CASA','HABITACIONES','Habitaciones'),
  ('CASA','JARDIN','Jardín'), ('CASA','PISCINA','Piscina'), ('CASA','GARAJE','Garaje'),
  ('CASA','SERVICIO','Área de servicio');

INSERT IGNORE INTO ubicacion (fcCodigo, fcNombre, fiSucursalId, fbActivo)
SELECT CONCAT(s.fcCodigo, '_', u.fcClave), u.fcNombre, s.fiId, 1
FROM tmp_suc_tipo t
JOIN sucursal s ON s.fcCodigo = t.fcSucursal
JOIN tmp_ubic u ON u.fcTipo = t.fcTipo
ORDER BY s.fiId, u.fcClave;

DROP TEMPORARY TABLE IF EXISTS tmp_act;
CREATE TEMPORARY TABLE tmp_act (fcTipo VARCHAR(10), fcClave VARCHAR(12), fcNombre VARCHAR(100), fcUbic VARCHAR(15), fcCategoria VARCHAR(30));
INSERT INTO tmp_act VALUES
  ('TIENDA','AA-SALA','Aire acondicionado sala de ventas','SALA_VENTAS','AIRE_ACONDICIONADO'),
  ('TIENDA','AA-OFI','Aire acondicionado oficina','OFICINA','AIRE_ACONDICIONADO'),
  ('TIENDA','TAB-EL','Tablero eléctrico principal','BODEGA','ELECTRICO'),
  ('TIENDA','UPS-CAJA','UPS de cajas','CAJA','ELECTRICO'),
  ('TIENDA','PE','Planta eléctrica','PARQUEO','PLANTAS_ELECTRICAS'),
  ('TIENDA','CORTINA','Cortina metálica principal','SALA_VENTAS','PUERTAS'),
  ('TIENDA','CCTV','Sistema de cámaras (CCTV)','OFICINA','SEGURIDAD'),
  ('TIENDA','ALARMA','Alarma contra robo','RECEPCION','SEGURIDAD'),
  ('TIENDA','LUM','Luminarias sala de ventas','SALA_VENTAS','ILUMINACION'),
  ('TIENDA','RACK','Estanterías de pasillos','PASILLOS','ESTRUCTURAS'),
  ('TIENDA','IMP-ETQ','Impresora de etiquetas','ETIQUETAS','OTROS'),
  ('TIENDA','BOMBA','Bomba de agua / cisterna','BANOS','PLOMERIA'),
  ('PLANTA','MONT-1','Montacargas 1','ZONA_CARGA','MONTACARGAS'),
  ('PLANTA','MONT-2','Montacargas 2','ZONA_CARGA','MONTACARGAS'),
  ('PLANTA','RAMPA','Rampa niveladora de carga','ZONA_CARGA','MONTACARGAS'),
  ('PLANTA','RACK','Racks de estibas','ESTIBAS','ESTRUCTURAS'),
  ('PLANTA','PORTON','Portón de acceso','PATIO','PUERTAS'),
  ('PLANTA','TAB-EL','Tablero eléctrico principal','PRODUCCION','ELECTRICO'),
  ('PLANTA','TRANSF','Transformador','PATIO','ELECTRICO'),
  ('PLANTA','PE','Planta eléctrica','PATIO','PLANTAS_ELECTRICAS'),
  ('PLANTA','COMPRESOR','Compresor de aire','TALLER','OTROS'),
  ('PLANTA','LUM','Luminarias de nave','PRODUCCION','ILUMINACION'),
  ('PLANTA','AA-OFI','Aire acondicionado oficinas','OFICINAS','AIRE_ACONDICIONADO'),
  ('PLANTA','CCTV','Sistema de cámaras (CCTV)','CASETA','SEGURIDAD'),
  ('PLANTA','EXTINT','Extintores','PRODUCCION','SEGURIDAD'),
  ('PLANTA','SENAL','Señalización de seguridad','PRODUCCION','SENALIZACION'),
  ('CASA','AA-SALA','Aire acondicionado sala','SALA','AIRE_ACONDICIONADO'),
  ('CASA','AA-HAB','Aire acondicionado habitaciones','HABITACIONES','AIRE_ACONDICIONADO'),
  ('CASA','BOMBA-PIS','Bomba de piscina','PISCINA','PLOMERIA'),
  ('CASA','CALENT','Calentador de agua','SERVICIO','PLOMERIA'),
  ('CASA','RIEGO','Sistema de riego','JARDIN','PLOMERIA'),
  ('CASA','PE','Planta eléctrica','GARAJE','PLANTAS_ELECTRICAS'),
  ('CASA','PORTON','Portón eléctrico','GARAJE','PUERTAS'),
  ('CASA','CCTV','Sistema de cámaras (CCTV)','GARAJE','SEGURIDAD');

INSERT IGNORE INTO activo (fcCodigo, fcNombre, fiSucursalId, fiUbicacionId, fiCategoriaId, fbActivo)
SELECT CONCAT(s.fcCodigo, '-', a.fcClave), a.fcNombre, s.fiId, u.fiId, c.fiId, 1
FROM tmp_suc_tipo t
JOIN sucursal s ON s.fcCodigo = t.fcSucursal
JOIN tmp_act a ON a.fcTipo = t.fcTipo
LEFT JOIN ubicacion u ON u.fcCodigo = CONCAT(s.fcCodigo, '_', a.fcUbic)
LEFT JOIN categoria c ON c.fcCodigo = a.fcCategoria
ORDER BY s.fiId, a.fcClave;

DROP TEMPORARY TABLE IF EXISTS tmp_suc_tipo;
DROP TEMPORARY TABLE IF EXISTS tmp_ubic;
DROP TEMPORARY TABLE IF EXISTS tmp_act;
