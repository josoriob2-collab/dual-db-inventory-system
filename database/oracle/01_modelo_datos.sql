-- ITEM 1 - Modelo

BEGIN
    FOR t IN (SELECT table_name FROM user_tables WHERE table_name IN ('MOVIMIENTO_INVENTARIO','DETALLE_PEDIDO','PEDIDO','AUDITORIA','PRODUCTO','CLIENTE')) LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
    END LOOP;
END;

CREATE TABLE cliente (
    id_cliente NUMBER(9) GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre VARCHAR2(100) NOT NULL,
    email VARCHAR2(120) NOT NULL UNIQUE
);
CREATE TABLE producto (
    id_producto NUMBER(9) GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre VARCHAR2(100) NOT NULL,
    precio NUMBER(12, 2) NOT NULL CHECK (precio > 0),
    stock NUMBER(9) DEFAULT 0 NOT NULL CHECK (stock >= 0)
);
CREATE TABLE pedido (
    id_pedido NUMBER(9) GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_cliente NUMBER(9) NOT NULL REFERENCES cliente(id_cliente),
    fecha TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    estado VARCHAR2(15) DEFAULT 'ABIERTO' NOT NULL CHECK (estado IN ('ABIERTO','ENTREGADO','CANCELADO')),
    total NUMBER(14, 2) DEFAULT 0 NOT NULL CHECK (total >= 0)
);
CREATE TABLE detalle_pedido (
    id_detalle NUMBER(9) GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_pedido NUMBER(9) NOT NULL REFERENCES pedido(id_pedido) ON DELETE CASCADE,
    id_producto NUMBER(9) NOT NULL REFERENCES producto(id_producto),
    cantidad NUMBER(9) NOT NULL CHECK (cantidad > 0),
    precio_unitario NUMBER(12, 2) DEFAULT 0 NOT NULL CHECK (precio_unitario >= 0)
);
CREATE TABLE movimiento_inventario (
    id_mov NUMBER(9) GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_producto NUMBER(9) NOT NULL REFERENCES producto(id_producto),
    id_pedido NUMBER(9) REFERENCES pedido(id_pedido) ON DELETE SET NULL,
    tipo VARCHAR2(10) NOT NULL CHECK (tipo IN ('SALIDA','ENTRADA')),
    cantidad NUMBER(9) NOT NULL CHECK (cantidad > 0),
    fecha TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);
CREATE TABLE auditoria (
    id_aud NUMBER(9) GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tabla VARCHAR2(50) NOT NULL,
    operacion VARCHAR2(10) NOT NULL,
    id_registro NUMBER(9),
    dato_anterior VARCHAR2(400),
    dato_nuevo VARCHAR2(400),
    usuario VARCHAR2(128) DEFAULT USER NOT NULL,
    fecha TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);
CREATE INDEX ix_pedido_cliente ON pedido(id_cliente);
CREATE INDEX ix_detalle_pedido ON detalle_pedido(id_pedido);
CREATE INDEX ix_detalle_prod ON detalle_pedido(id_producto);
CREATE INDEX ix_mov_producto ON movimiento_inventario(id_producto);
CREATE INDEX ix_mov_pedido ON movimiento_inventario(id_pedido);
INSERT INTO cliente(nombre, email) VALUES (UNISTR('Juan Rodr\00EDguez'),'juan@correo.com');
INSERT INTO cliente(nombre, email) VALUES (UNISTR('Luis G\00F3mez'),'luis@correo.com');
INSERT INTO producto(nombre, precio, stock) VALUES ('Teclado', 50000, 20);
INSERT INTO producto(nombre, precio, stock) VALUES ('Mouse', 25000, 30);
INSERT INTO producto(nombre, precio, stock) VALUES ('Monitor', 600000, 5);
COMMIT;

SELECT table_name FROM user_tables WHERE table_name IN ('MOVIMIENTO_INVENTARIO','DETALLE_PEDIDO','PEDIDO','AUDITORIA','PRODUCTO','CLIENTE');

SELECT * FROM cliente;
SELECT * FROM producto;

DECLARE
    correcto NUMBER;
BEGIN
    SELECT CASE WHEN ((SELECT COUNT(*) FROM cliente) = 2
        AND (SELECT COUNT(*) FROM cliente WHERE id_cliente = 1 AND nombre = UNISTR('Juan Rodr\00EDguez')) = 1
        AND (SELECT COUNT(*) FROM cliente WHERE id_cliente = 2 AND nombre = UNISTR('Luis G\00F3mez')) = 1
        AND (SELECT COUNT(*) FROM producto) = 3) THEN 1 ELSE 0 END INTO correcto FROM dual;
    IF correcto = 0 THEN
        RAISE_APPLICATION_ERROR(-20990, 'FALLO: datos iniciales');
    END IF;
    DBMS_OUTPUT.PUT_LINE('OK: datos iniciales');
END;
