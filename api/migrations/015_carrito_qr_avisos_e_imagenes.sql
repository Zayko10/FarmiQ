-- HU06: varias reservas creadas juntas desde el carrito comparten un mismo pedido (se pagan juntas).
-- HU18: marca para no repetir el aviso de "tu reserva está por vencer".
-- HU25: imagen del producto en el catálogo.
ALTER TABLE reservas
  ADD COLUMN pedido_id TEXT,
  ADD COLUMN aviso_expiracion_en TIMESTAMPTZ;

CREATE INDEX reservas_pedido_idx ON reservas (pedido_id) WHERE pedido_id IS NOT NULL;

ALTER TABLE medicamentos
  ADD COLUMN imagen_url TEXT,
  ADD COLUMN actualizado_en TIMESTAMPTZ NOT NULL DEFAULT now();
