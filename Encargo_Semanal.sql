-- CASO 1: REPORTE DE CLIENTES
-- Se utiliza INITCAP para el nombre y TO_CHAR para formatear el RUT y la fecha.
-- La subconsulta con INTERSECT asegura que la tarjeta cumpla AMBAS condiciones.
SELECT
    INITCAP(c.pnombre || ' ' || c.appaterno || ' ' || NVL(c.apmaterno,'')) AS "Nombre Cliente",
    TO_CHAR(c.numrun,'FM999G999G999') || '-' || UPPER(c.dvrun)             AS "RUT Cliente",
    TO_CHAR(c.fecha_inscripcion,'MON-YYYY')                                AS "Fecha Inscripción",
    CASE
        WHEN c.cod_region IN (1,2,3,4,15) THEN 'Zona Norte'
        WHEN c.cod_region IN (5,6,7,8,13,16) THEN 'Zona Centro'
        WHEN c.cod_region IN (9,10,11,12,14) THEN 'Zona Sur'
        ELSE 'Sin Clasificar'
    END                                                                    AS "Zona Cliente",
    tc.nombre_tipo_cliente                                                 AS "Tipo Cliente",
    COUNT(t.nro_transaccion)                                               AS "Transacciones",
    t.nro_tarjeta                                                          AS "Número Tarjeta",
    TO_CHAR(tj.cupo_compra,'L999G999G999')                                 AS "Cupo Compra",
    TO_CHAR(tj.cupo_disp_compra,'L999G999G999')                            AS "Cupo Disponible",
    CASE
        WHEN tj.cupo_compra = 0 THEN 0
        ELSE ROUND(tj.cupo_disp_compra / tj.cupo_compra * 100)
    END                                                                    AS "Disponibilidad %"
FROM CLIENTE c
JOIN TIPO_CLIENTE tc       ON c.cod_tipo_cliente = tc.cod_tipo_cliente
JOIN TARJETA_CLIENTE tj    ON c.numrun = tj.numrun
JOIN TRANSACCION_TARJETA_CLIENTE t
     ON tj.nro_tarjeta = t.nro_tarjeta
    AND EXTRACT(YEAR FROM t.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1
WHERE tj.nro_tarjeta IN (
    SELECT nro_tarjeta
    FROM TRANSACCION_TARJETA_CLIENTE
    WHERE EXTRACT(YEAR FROM fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1
    GROUP BY nro_tarjeta
    HAVING COUNT(*) >= &CANTIDAD_MINIMA
    INTERSECT
    SELECT t2.nro_tarjeta
    FROM TRANSACCION_TARJETA_CLIENTE t2
    JOIN TIPO_TRANSACCION_TARJETA tp
         ON t2.cod_tptran_tarjeta = tp.cod_tptran_tarjeta
    WHERE EXTRACT(YEAR FROM t2.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1
      AND tp.nombre_tptran_tarjeta IN ('Avance en Efectivo','Súper Avance en Efectivo')
)
GROUP BY
    c.pnombre, c.appaterno, c.apmaterno, c.numrun, c.dvrun,
    c.fecha_inscripcion, c.cod_region, tc.nombre_tipo_cliente,
    t.nro_tarjeta, tj.cupo_compra, tj.cupo_disp_compra
ORDER BY
    COUNT(t.nro_transaccion) DESC,
    CASE
        WHEN c.cod_region IN (1,2,3,4,15) THEN 'Zona Norte'
        WHEN c.cod_region IN (5,6,7,8,13,16) THEN 'Zona Centro'
        WHEN c.cod_region IN (9,10,11,12,14) THEN 'Zona Sur'
        ELSE 'Sin Clasificar'
    END ASC,
    c.pnombre ASC;


-- CASO 2: RESUMEN DE COMPRA
INSERT INTO RESUMEN_COMPRA_AVANCE_PUNTOS
    (run_cliente, nombre_cliente, monto_compras_avances,
     categorizacion_cliente, puntos)
SELECT
    TO_CHAR(c.numrun,'FM999G999G999') || '-' || LOWER(c.dvrun)          AS run_cliente,
    INITCAP(c.pnombre || ' ' || NVL(c.snombre,'') || ' ' ||
            c.appaterno || ' ' || NVL(c.apmaterno,''))                   AS nombre_cliente,
    TO_CHAR(NVL(SUM(t.monto_total_transaccion),0),'L999G999G999')        AS monto_compras_avances,
    CASE
        WHEN NVL(SUM(t.monto_total_transaccion),0) BETWEEN 0 AND 99999          THEN 'SIN CATEGORIA'
        WHEN NVL(SUM(t.monto_total_transaccion),0) BETWEEN 100000 AND 1000000   THEN 'BRONCE'
        WHEN NVL(SUM(t.monto_total_transaccion),0) BETWEEN 1000001 AND 4000000  THEN 'PLATA'
        WHEN NVL(SUM(t.monto_total_transaccion),0) BETWEEN 4000001 AND 8000000  THEN 'SILVER'
        WHEN NVL(SUM(t.monto_total_transaccion),0) BETWEEN 8000001 AND 15000000 THEN 'GOLD'
        ELSE 'PLATINUM'
    END                                                                  AS categorizacion_cliente,
    0                                                                    AS puntos
FROM CLIENTE c
JOIN TARJETA_CLIENTE tj ON c.numrun = tj.numrun
LEFT JOIN TRANSACCION_TARJETA_CLIENTE t
       ON tj.nro_tarjeta = t.nro_tarjeta
      AND EXTRACT(YEAR FROM t.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1
WHERE EXTRACT(YEAR FROM c.fecha_inscripcion)
        BETWEEN EXTRACT(YEAR FROM SYSDATE) - 10
            AND EXTRACT(YEAR FROM SYSDATE) - 1
GROUP BY
    c.numrun, c.dvrun, c.pnombre, c.snombre,
    c.appaterno, c.apmaterno;

-- Verificación del orden
SELECT * FROM RESUMEN_COMPRA_AVANCE_PUNTOS ORDER BY nombre_cliente ASC;


-- CASO 3: CALCULO DE PUNTOS (CORREGIDO)
-- Fórmula: 250 puntos por cada $10.000 acumulados. (Monto / 10.000) * 250
UPDATE RESUMEN_COMPRA_AVANCE_PUNTOS
SET puntos = ROUND( ( TO_NUMBER(REPLACE(REPLACE(monto_compras_avances, '$', ''), '.', '')) / 10000 ) * 250 )
WHERE categorizacion_cliente != 'SIN CATEGORIA'
  AND run_cliente IN (
      SELECT TO_CHAR(c.numrun,'FM999G999G999') || '-' || LOWER(c.dvrun)
      FROM CLIENTE c
      JOIN TARJETA_CLIENTE t ON c.numrun = t.numrun
      WHERE t.cupo_compra >= 1000000
  );

COMMIT;

-- Verificación final
SELECT * FROM RESUMEN_COMPRA_AVANCE_PUNTOS ORDER BY nombre_cliente ASC;
