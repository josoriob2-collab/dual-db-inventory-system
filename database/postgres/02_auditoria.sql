SET standard_conforming_strings = on;
SET search_path TO public;

SELECT 'ITEM 2 - Auditoria' AS etapa;

CREATE OR REPLACE FUNCTION auditar_producto() RETURNS trigger LANGUAGE plpgsql AS '
DECLARE
    anterior text;
    nuevo text;
    registro integer;
BEGIN
    IF TG_OP = ''UPDATE'' AND OLD.precio = NEW.precio AND OLD.stock = NEW.stock THEN
           RETURN NEW;
    END IF;
    IF TG_OP <> ''INSERT'' THEN
        anterior := ''precio=''||OLD.precio||'', stock=''||OLD.stock; registro := OLD.id_producto;
    END IF;
    IF TG_OP <> ''DELETE'' THEN
        nuevo := ''precio=''||NEW.precio||'', stock=''||NEW.stock; registro := NEW.id_producto;
    END IF;
    INSERT INTO auditoria(tabla, operacion, id_registro, dato_anterior, dato_nuevo) VALUES (''producto'', TG_OP, registro, anterior, nuevo);
    RETURN NULL;
END;
';
CREATE TRIGGER tr_auditar_producto AFTER INSERT OR UPDATE OR DELETE ON producto FOR EACH ROW EXECUTE FUNCTION auditar_producto();

INSERT INTO producto(nombre, precio, stock) VALUES ('Temporal', 1000, 10);
SELECT * FROM auditoria ORDER BY id_aud;
UPDATE producto SET precio = 1200 WHERE nombre = 'Temporal';
SELECT * FROM auditoria ORDER BY id_aud;
UPDATE producto SET nombre = 'Temporal renombrado' WHERE nombre = 'Temporal';
SELECT COUNT(*) AS auditorias_esperadas_2 FROM auditoria;
DELETE FROM producto WHERE nombre = 'Temporal renombrado';
COMMIT;
SELECT * FROM auditoria ORDER BY id_aud;

DO '
BEGIN
    IF NOT ((SELECT COUNT(*) FROM auditoria) = 3
        AND (SELECT COUNT(*) FROM auditoria WHERE operacion = ''INSERT'' AND dato_anterior IS NULL AND dato_nuevo LIKE ''%1000%'') = 1
        AND (SELECT COUNT(*) FROM auditoria WHERE operacion = ''UPDATE'' AND dato_anterior LIKE ''%1000%'' AND dato_nuevo LIKE ''%1200%'') = 1
        AND (SELECT COUNT(*) FROM auditoria WHERE operacion = ''DELETE'' AND dato_nuevo IS NULL) = 1) THEN
        RAISE EXCEPTION ''FALLO: auditoria completa'';
    END IF;
    RAISE NOTICE ''OK: auditoria completa'';
END;
';
