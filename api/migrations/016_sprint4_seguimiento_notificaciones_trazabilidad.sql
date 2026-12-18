-- Sprint 4 (MVP): seguimiento de reservas, notificaciones, trazabilidad del inventario y optimización.

-- HU12: fecha y hora de la última actualización del estado de cada reserva.
ALTER TABLE reservas
  ADD COLUMN expirada_en    TIMESTAMPTZ,
  ADD COLUMN actualizado_en TIMESTAMPTZ NOT NULL DEFAULT now();

UPDATE reservas
   SET expirada_en = CASE WHEN estado = 'expirada' THEN expira_en END,
       actualizado_en = GREATEST(creado_en,
                                 COALESCE(pagada_en, creado_en),
                                 COALESCE(entregada_en, creado_en),
                                 COALESCE(cancelada_en, creado_en),
                                 CASE WHEN estado = 'expirada' THEN expira_en ELSE creado_en END);

-- Cada cambio de estado renueva la marca de tiempo (la app la muestra como "Actualizado ...").
CREATE OR REPLACE FUNCTION reservas_marcar_actualizacion() RETURNS trigger AS $$
BEGIN
  IF NEW.estado IS DISTINCT FROM OLD.estado THEN
    NEW.actualizado_en := now();
    IF NEW.estado = 'expirada' AND NEW.expirada_en IS NULL THEN
      NEW.expirada_en := now();
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER reservas_actualizacion
  BEFORE UPDATE ON reservas
  FOR EACH ROW EXECUTE FUNCTION reservas_marcar_actualizacion();

-- HU18: bandeja de notificaciones del cliente (aviso preventivo y aviso de vencimiento).
CREATE TABLE notificaciones (
  id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  usuario_id  BIGINT NOT NULL REFERENCES usuarios(id) ON DELETE CASCADE,
  tipo        TEXT NOT NULL,
  titulo      TEXT NOT NULL,
  mensaje     TEXT NOT NULL,
  reserva_id  BIGINT REFERENCES reservas(id) ON DELETE CASCADE,
  pedido_id   TEXT,
  leida       BOOLEAN NOT NULL DEFAULT false,
  creado_en   TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT notificaciones_tipo_valido CHECK (tipo IN ('por_vencer', 'vencida'))
);

CREATE INDEX notificaciones_usuario_idx ON notificaciones (usuario_id, creado_en DESC);
-- Una sola notificación de cada tipo por reserva (evita duplicados, HU18 escenario 2)
CREATE UNIQUE INDEX notificaciones_unica_por_reserva ON notificaciones (reserva_id, tipo);

-- HU27/HU28: quién actualizó por última vez cada producto del inventario.
ALTER TABLE inventario
  ADD COLUMN actualizado_por BIGINT REFERENCES usuarios(id) ON DELETE SET NULL;

-- HU28: registro de cada carga masiva (trazabilidad).
CREATE TABLE importaciones (
  id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  botica_id    BIGINT NOT NULL REFERENCES boticas(id) ON DELETE CASCADE,
  usuario_id   BIGINT REFERENCES usuarios(id) ON DELETE SET NULL,
  archivo      TEXT,
  filas        INTEGER NOT NULL,
  actualizados INTEGER NOT NULL DEFAULT 0,
  agregados    INTEGER NOT NULL DEFAULT 0,
  creados      INTEGER NOT NULL DEFAULT 0,
  sin_cambios  INTEGER NOT NULL DEFAULT 0,
  creado_en    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX importaciones_botica_idx ON importaciones (botica_id, creado_en DESC);

-- Optimización (tarea 9 del Sprint 4): las reservas ya tenían índices por usuario, botica y vencimiento
-- (migración 011). Faltaba el de inventario por botica y fecha de actualización, que usa la alerta de HU27.
CREATE INDEX IF NOT EXISTS inventario_botica_actualizado_idx ON inventario (botica_id, actualizado_en);
