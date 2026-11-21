-- 106_montacargas_tablas.sql
-- Módulo Montacargas (reemplaza el Forms "Control operativo de montacargas FEFASA").
-- Tablas: montacargas (equipos), montacargasopcion (checklist y listas, editables),
--         montacargasregistro (cada envío del formulario), montacargasregistrodetalle (respuestas del checklist / zonas).
-- Pantallas: MONTACARGAS (llenar registros, ver los propios) y MONTACARGAS_GESTION (ver todos, administrar equipos).
-- Idempotente: CREATE TABLE IF NOT EXISTS + INSERT IGNORE sobre llaves únicas.
-- Aplicar: docker exec -i MariaLocal sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" faramantenimiento' < db/migrations/106_montacargas_tablas.sql

SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS montacargas (
  fiId INT NOT NULL AUTO_INCREMENT,
  fcCodigo VARCHAR(30) NOT NULL,
  fcNombre VARCHAR(150) NOT NULL,
  fiSucursalId INT NOT NULL,
  fiUbicacionId INT NULL COMMENT 'Bodega / área donde opera',
  fiActivoId INT NULL COMMENT 'Activo vinculado (tickets y hoja de vida)',
  fcMarca VARCHAR(80) NULL,
  fcModelo VARCHAR(80) NULL,
  fnHorometro DECIMAL(10,1) NOT NULL DEFAULT 0 COMMENT 'Último horómetro registrado',
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  fdModificado DATETIME NULL,
  fiModificadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_montacargas_codigo (fcCodigo),
  UNIQUE KEY uk_montacargas_activo (fiActivoId),
  KEY ix_montacargas_sucursal (fiSucursalId),
  KEY ix_montacargas_ubicacion (fiUbicacionId),
  KEY ix_montacargas_activo_fb (fbActivo),
  CONSTRAINT fk_montacargas_sucursal FOREIGN KEY (fiSucursalId) REFERENCES sucursal (fiId),
  CONSTRAINT fk_montacargas_ubicacion FOREIGN KEY (fiUbicacionId) REFERENCES ubicacion (fiId),
  CONSTRAINT fk_montacargas_activo FOREIGN KEY (fiActivoId) REFERENCES activo (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Grupos: CHK_GENERAL, CHK_CONTROLES, CHK_HIDRAULICO, CHK_MOTOR, CHK_SEGURIDAD (checklist BUENO/MALO/NA),
--         ZONA_FALLA (anomalía), MOTIVO_TRASLADO, CONDICION (entrega/recepción).
CREATE TABLE IF NOT EXISTS montacargasopcion (
  fiId INT NOT NULL AUTO_INCREMENT,
  fcGrupo VARCHAR(30) NOT NULL,
  fcCodigo VARCHAR(40) NOT NULL,
  fcNombre VARCHAR(150) NOT NULL,
  fiOrden INT NOT NULL DEFAULT 0,
  fbObligatorio TINYINT(1) NOT NULL DEFAULT 1 COMMENT 'Checklist: respuesta obligatoria',
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  fdModificado DATETIME NULL,
  fiModificadoPor INT NULL,
  fbActivo TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_mcopcion_grupo_codigo (fcGrupo, fcCodigo),
  KEY ix_mcopcion_grupo (fcGrupo, fiOrden)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- fcTipo: INSPECCION, ANOMALIA, GAS, SALIDA, RECEPCION. fcTurno: DIA, NOCHE, DESCARGA.
CREATE TABLE IF NOT EXISTS montacargasregistro (
  fiId INT NOT NULL AUTO_INCREMENT,
  fiMontacargasId INT NOT NULL,
  fiSucursalId INT NOT NULL COMMENT 'Sucursal del montacargas al momento del registro',
  fiUbicacionId INT NULL,
  fiUsuarioId INT NOT NULL COMMENT 'Operador (usuario en sesión)',
  fcTipo VARCHAR(20) NOT NULL,
  fcTurno VARCHAR(20) NOT NULL,
  fnHorometro DECIMAL(10,1) NOT NULL,
  fdFecha DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  -- Inspección
  fcResultado VARCHAR(20) NULL COMMENT 'SIN_FALLA, CON_FALLA, NO_SEGURO',
  fbAnomalia TINYINT(1) NULL,
  fcDescripcionFalla TEXT NULL,
  fcDetalleRuido TEXT NULL,
  -- Anomalía
  fcPuedeOperar VARCHAR(20) NULL COMMENT 'SI, REVISION, NO',
  -- Gas LPG
  fnLibrasGas DECIMAL(10,2) NULL,
  fbCondicionInsegura TINYINT(1) NULL,
  -- Salida / recepción
  fiMotivoTrasladoId INT NULL,
  fiSucursalOrigenId INT NULL,
  fcAreaOrigen VARCHAR(150) NULL,
  fiSucursalDestinoId INT NULL,
  fcAreaDestino VARCHAR(150) NULL,
  fcResponsable VARCHAR(150) NULL COMMENT 'Quien entrega (salida) o quien entregó (recepción)',
  fiCondicionId INT NULL,
  fcAutoriza VARCHAR(150) NULL,
  -- Común
  fcObservaciones TEXT NULL,
  fiTicketId INT NULL COMMENT 'Ticket generado automáticamente',
  fdCreado DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fiCreadoPor INT NULL,
  PRIMARY KEY (fiId),
  KEY ix_mcreg_montacargas (fiMontacargasId, fdFecha),
  KEY ix_mcreg_sucursal (fiSucursalId, fdFecha),
  KEY ix_mcreg_usuario (fiUsuarioId),
  KEY ix_mcreg_tipo (fcTipo, fdFecha),
  KEY ix_mcreg_ticket (fiTicketId),
  CONSTRAINT fk_mcreg_montacargas FOREIGN KEY (fiMontacargasId) REFERENCES montacargas (fiId),
  CONSTRAINT fk_mcreg_sucursal FOREIGN KEY (fiSucursalId) REFERENCES sucursal (fiId),
  CONSTRAINT fk_mcreg_ubicacion FOREIGN KEY (fiUbicacionId) REFERENCES ubicacion (fiId),
  CONSTRAINT fk_mcreg_usuario FOREIGN KEY (fiUsuarioId) REFERENCES usuario (fiId),
  CONSTRAINT fk_mcreg_motivo FOREIGN KEY (fiMotivoTrasladoId) REFERENCES montacargasopcion (fiId),
  CONSTRAINT fk_mcreg_condicion FOREIGN KEY (fiCondicionId) REFERENCES montacargasopcion (fiId),
  CONSTRAINT fk_mcreg_origen FOREIGN KEY (fiSucursalOrigenId) REFERENCES sucursal (fiId),
  CONSTRAINT fk_mcreg_destino FOREIGN KEY (fiSucursalDestinoId) REFERENCES sucursal (fiId),
  CONSTRAINT fk_mcreg_ticket FOREIGN KEY (fiTicketId) REFERENCES ticket (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- fcValor: BUENO, MALO, NA (checklist) o SI (zona de falla marcada).
CREATE TABLE IF NOT EXISTS montacargasregistrodetalle (
  fiId INT NOT NULL AUTO_INCREMENT,
  fiRegistroId INT NOT NULL,
  fiOpcionId INT NOT NULL,
  fcValor VARCHAR(10) NOT NULL,
  PRIMARY KEY (fiId),
  UNIQUE KEY uk_mcdet_registro_opcion (fiRegistroId, fiOpcionId),
  KEY ix_mcdet_opcion (fiOpcionId),
  CONSTRAINT fk_mcdet_registro FOREIGN KEY (fiRegistroId) REFERENCES montacargasregistro (fiId),
  CONSTRAINT fk_mcdet_opcion FOREIGN KEY (fiOpcionId) REFERENCES montacargasopcion (fiId)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Opciones (mismas preguntas del Forms actual)
INSERT IGNORE INTO montacargasopcion (fcGrupo, fcCodigo, fcNombre, fiOrden, fbObligatorio) VALUES
  ('CHK_GENERAL','LLANTAS','Llantas',1,1),
  ('CHK_GENERAL','HORQUILLAS','Horquillas',2,1),
  ('CHK_GENERAL','MASTIL','Mástil',3,1),
  ('CHK_GENERAL','CADENAS_MANGUERAS','Cadenas y mangueras',4,1),
  ('CHK_GENERAL','FUGAS_ACEITE','Fugas de aceite',5,1),
  ('CHK_GENERAL','TANQUE_GAS','Tanque de gas LPG',6,1),
  ('CHK_CONTROLES','FRENOS','Frenos',1,1),
  ('CHK_CONTROLES','FRENO_PARQUEO','Freno de parqueo',2,1),
  ('CHK_CONTROLES','DIRECCION','Dirección',3,1),
  ('CHK_CONTROLES','BOCINA','Bocina',4,1),
  ('CHK_CONTROLES','CINTURON','Cinturón',5,1),
  ('CHK_CONTROLES','ESPEJOS','Espejos retrovisores',6,1),
  ('CHK_CONTROLES','ALARMA_REVERSA','Alarma de reversa',7,1),
  ('CHK_CONTROLES','LUCES','Luces',8,1),
  ('CHK_CONTROLES','LUCES_TRASERAS','Luces traseras',9,1),
  ('CHK_HIDRAULICO','ELEVACION_HORQUILLAS','Elevación y descenso de horquillas',1,1),
  ('CHK_HIDRAULICO','INCLINACION_MASTIL','Inclinación del mástil',2,1),
  ('CHK_HIDRAULICO','DESPLAZAMIENTO_LATERAL','Desplazamiento lateral',3,1),
  ('CHK_HIDRAULICO','CILINDRO','Cilindro hidráulico',4,1),
  ('CHK_HIDRAULICO','MASTIL_SUAVE','Funciona suave el mástil',5,1),
  ('CHK_HIDRAULICO','RUIDOS_ANORMALES','Ruidos anormales',6,1),
  ('CHK_MOTOR','RUIDOS_MOTOR','Ruidos en el motor',1,1),
  ('CHK_MOTOR','FUNCIONAMIENTO_MOTOR','Funcionamiento del motor',2,1),
  ('CHK_SEGURIDAD','ASIENTOS','Asientos',1,0),
  ('CHK_SEGURIDAD','TECHO_PROTECTOR','Techo protector',2,0),
  ('CHK_SEGURIDAD','RESPALDO_CARGA','Respaldo de carga',3,0),
  ('ZONA_FALLA','LLANTAS','Llantas',1,0),
  ('ZONA_FALLA','HORQUILLAS','Horquillas',2,0),
  ('ZONA_FALLA','MASTIL','Mástil / cadenas o mangueras',3,0),
  ('ZONA_FALLA','HIDRAULICO','Sistema hidráulico',4,0),
  ('ZONA_FALLA','FRENOS','Frenos',5,0),
  ('ZONA_FALLA','DIRECCION','Dirección',6,0),
  ('ZONA_FALLA','MOTOR','Motor',7,0),
  ('ZONA_FALLA','ELECTRICO','Batería / sistema eléctrico',8,0),
  ('ZONA_FALLA','CONTROLES','Controles',9,0),
  ('ZONA_FALLA','TABLERO','Tablero',10,0),
  ('ZONA_FALLA','LUCES','Luces',11,0),
  ('ZONA_FALLA','OTROS','Otros',12,0),
  ('MOTIVO_TRASLADO','NECESIDAD_OPERATIVA','Necesidad operativa',1,0),
  ('MOTIVO_TRASLADO','SUSTITUCION','Sustitución de otro equipo',2,0),
  ('MOTIVO_TRASLADO','MANTENIMIENTO','Mantenimiento',3,0),
  ('MOTIVO_TRASLADO','PRESTAMO','Préstamo temporal',4,0),
  ('MOTIVO_TRASLADO','REUBICACION','Reubicación permanente',5,0),
  ('MOTIVO_TRASLADO','OTROS','Otros',6,0),
  ('CONDICION','OPERATIVO','Operativo',1,0),
  ('CONDICION','OPERATIVO_OBS','Operativo con observación',2,0),
  ('CONDICION','FUERA_SERVICIO','Fuera de servicio',3,0),
  ('CONDICION','PENDIENTE_TALLER','Pendiente de revisión de taller',4,0);

-- Equipos iniciales: los activos "Montacargas 1/2" de cada planta.
INSERT IGNORE INTO montacargas (fcCodigo, fcNombre, fiSucursalId, fiUbicacionId, fiActivoId, fbActivo)
SELECT a.fcCodigo, CONCAT(a.fcNombre, ' · ', s.fcNombre), a.fiSucursalId, a.fiUbicacionId, a.fiId, 1
FROM activo a
JOIN sucursal s ON s.fiId = a.fiSucursalId
WHERE a.fcCodigo LIKE '%-MONT-%' AND a.fbActivo = 1;

-- Permisos
INSERT IGNORE INTO pantalla (fcCodigo, fcNombre, fcDescripcion, fiOrden, fbActivo) VALUES
  ('MONTACARGAS', 'Montacargas', 'Llenar inspección, anomalías, gas y traslados de montacargas', 60, 1),
  ('MONTACARGAS_GESTION', 'Montacargas · gestión', 'Ver todos los registros y administrar equipos', 61, 1);

INSERT IGNORE INTO rolpermiso (fiRolId, fiPantallaId, fiCreadoPor)
SELECT r.fiId, p.fiId, 1 FROM rol r CROSS JOIN pantalla p
WHERE p.fcCodigo = 'MONTACARGAS' AND r.fcCodigo IN ('ADMIN','MANTENIMIENTO','JEFATURA','SOLICITANTE');

INSERT IGNORE INTO rolpermiso (fiRolId, fiPantallaId, fiCreadoPor)
SELECT r.fiId, p.fiId, 1 FROM rol r CROSS JOIN pantalla p
WHERE p.fcCodigo = 'MONTACARGAS_GESTION' AND r.fcCodigo IN ('ADMIN','MANTENIMIENTO','JEFATURA','GERENCIA');
