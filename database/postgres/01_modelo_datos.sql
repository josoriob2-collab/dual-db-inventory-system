SET standard_conforming_strings = on;

-- Ejecutar en tienda.public, con autocommit y sin transaccion externa.
-- Recrea las tablas del proyecto. Usar un entorno exclusivo de pruebas.
DO '
BEGIN
    IF current_database() <> ''tienda'' THEN
        RAISE EXCEPTION ''Conecte a la base de pruebas tienda'';
    END IF;
END;
';
SET search_path TO public;

SELECT 'ITEM 1 - Modelo' AS etapa;

BEGIN;
DROP TABLE IF EXISTS movimiento_inventario, detalle_pedido, pedido, auditoria, producto, cliente;
DROP PROCEDURE IF EXISTS registrar_pedido(integer, integer, integer);

CREATE TABLE cliente (
    id_cliente INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    email VARCHAR(120) NOT NULL UNIQUE
);
CREATE TABLE producto (
    id_producto INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    precio NUMERIC(12, 2) NOT NULL CHECK (precio > 0),
    stock INTEGER DEFAULT 0 NOT NULL CHECK (stock BETWEEN 0 AND 999999999)
);
CREATE TABLE pedido (
    id_pedido INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_cliente INTEGER NOT NULL REFERENCES cliente(id_cliente),
    fecha TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
    estado VARCHAR(15) DEFAULT 'ABIERTO' NOT NULL CHECK (estado IN ('ABIERTO','ENTREGADO','CANCELADO')),
    total NUMERIC(14, 2) DEFAULT 0 NOT NULL CHECK (total >= 0)
);
CREATE TABLE detalle_pedido (
    id_detalle INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_pedido INTEGER NOT NULL REFERENCES pedido(id_pedido) ON DELETE CASCADE,
    id_producto INTEGER NOT NULL REFERENCES producto(id_producto),
    cantidad INTEGER NOT NULL CHECK (cantidad BETWEEN 1 AND 999999999),
    precio_unitario NUMERIC(12, 2) DEFAULT 0 NOT NULL CHECK (precio_unitario >= 0)
);
CREATE TABLE movimiento_inventario (
    id_mov INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_producto INTEGER NOT NULL REFERENCES producto(id_producto),
    id_pedido INTEGER REFERENCES pedido(id_pedido) ON DELETE SET NULL,
    tipo VARCHAR(10) NOT NULL CHECK (tipo IN ('SALIDA','ENTRADA')),
    cantidad INTEGER NOT NULL CHECK (cantidad BETWEEN 1 AND 999999999),
    fecha TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);
CREATE TABLE auditoria (
    id_aud INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tabla VARCHAR(50) NOT NULL,
    operacion VARCHAR(10) NOT NULL,
    id_registro INTEGER,
    dato_anterior VARCHAR(400),
    dato_nuevo VARCHAR(400),
    usuario VARCHAR(128) DEFAULT CURRENT_USER NOT NULL,
    fecha TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);
CREATE INDEX ix_pedido_cliente ON pedido(id_cliente);
CREATE INDEX ix_detalle_pedido ON detalle_pedido(id_pedido);
CREATE INDEX ix_detalle_prod ON detalle_pedido(id_producto);
CREATE INDEX ix_mov_producto ON movimiento_inventario(id_producto);
CREATE INDEX ix_mov_pedido ON movimiento_inventario(id_pedido);
INSERT INTO cliente(nombre, email) VALUES (U&'Juan Rodr\00EDguez','juan@correo.com');
INSERT INTO cliente(nombre, email) VALUES (U&'Luis G\00F3mez','luis@correo.com');
INSERT INTO producto(nombre, precio, stock) VALUES ('Teclado', 50000, 20);
INSERT INTO producto(nombre, precio, stock) VALUES ('Mouse', 25000, 30);
INSERT INTO producto(nombre, precio, stock) VALUES ('Monitor', 600000, 5);
COMMIT;

SELECT table_name FROM information_schema.tables WHERE table_schema = current_schema() AND table_name IN ('movimiento_inventario','detalle_pedido','pedido','auditoria','producto','cliente');

SELECT * FROM cliente;
SELECT * FROM producto;

DO '
BEGIN
    IF NOT ((SELECT COUNT(*) FROM cliente) = 2
        AND (SELECT COUNT(*) FROM cliente WHERE id_cliente = 1 AND nombre = U&''Juan Rodr\00EDguez'') = 1
        AND (SELECT COUNT(*) FROM cliente WHERE id_cliente = 2 AND nombre = U&''Luis G\00F3mez'') = 1
        AND (SELECT COUNT(*) FROM producto) = 3) THEN
        RAISE EXCEPTION ''FALLO: datos iniciales'';
    END IF;
    RAISE NOTICE ''OK: datos iniciales'';
END;
';
