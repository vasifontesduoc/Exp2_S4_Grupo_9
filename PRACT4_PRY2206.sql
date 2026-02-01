-----------------------------------------------
-- SOLUCIÓN A CASOS SEMANA 4
-- Valeria Sifontes y Bastián Valdivia
-- Grupo 9
-----------------------------------------------

SET SERVEROUTPUT ON;

------------------------------------------------
-- variables bind

VARIABLE b_tramo_1 NUMBER;
VARIABLE b_tramo_2 NUMBER;
VARIABLE b_tramo_3 NUMBER;

EXEC :b_tramo_1 := 500000;
EXEC :b_tramo_2 := 700000;
EXEC :b_tramo_3 := 900000;

------------------------------------------------
-- bloque pl/sql

DECLARE
    ------------------------------------------------
    -- varray de puntos
    
    TYPE t_puntos IS VARRAY(4) OF NUMBER;
    v_puntos t_puntos := t_puntos(250, 300, 550, 700);

    ------------------------------------------------
    -- cursor sin parámetro
    
    TYPE ref_cur_detalle IS REF CURSOR;
    v_cur_detalle ref_cur_detalle;

    ------------------------------------------------
    -- cursor con parámetro
    -- obtiene el año a procesar
    
    CURSOR c_anno IS
        SELECT EXTRACT(YEAR FROM SYSDATE) - 1 AS anno_proc
        FROM dual;

    ------------------------------------------------
    -- registro pl/sql
    
    TYPE r_detalle IS RECORD (
        numrun              cliente.numrun%TYPE,
        dvrun               cliente.dvrun%TYPE,
        nro_tarjeta         tarjeta_cliente.nro_tarjeta%TYPE,
        nro_transaccion     transaccion_tarjeta_cliente.nro_transaccion%TYPE,
        fecha_transaccion   transaccion_tarjeta_cliente.fecha_transaccion%TYPE,
        tipo_transaccion    tipo_transaccion_tarjeta.nombre_tptran_tarjeta%TYPE,
        monto_transaccion   transaccion_tarjeta_cliente.monto_transaccion%TYPE,
        cod_tipo_cliente    cliente.cod_tipo_cliente%TYPE,
        monto_anual_total   NUMBER
    );
    v_reg r_detalle;

    ------------------------------------------------
    -- variables de control
    v_anno_proc   NUMBER;
    v_puntos_calc NUMBER;
    v_cont        NUMBER := 0;

BEGIN
    ------------------------------------------------
    -- obtención del año a procesar (cursos explícito)
    
    OPEN c_anno;
    FETCH c_anno INTO v_anno_proc;
    CLOSE c_anno;

    DBMS_OUTPUT.PUT_LINE('------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('INICIANDO PROCESO CÍRCULO ALL THE BEST');
    DBMS_OUTPUT.PUT_LINE('AÑO PROCESADO: ' || v_anno_proc);
    DBMS_OUTPUT.PUT_LINE('------------------------------------------');

    ------------------------------------------------
    -- limpieza de tablas
    
    EXECUTE IMMEDIATE 'TRUNCATE TABLE detalle_puntos_tarjeta_catb';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE resumen_puntos_tarjeta_catb';

    ------------------------------------------------
    -- apertura del ref cursor
    
    OPEN v_cur_detalle FOR
        SELECT
            cl.numrun,
            cl.dvrun,
            tc.nro_tarjeta,
            tr.nro_transaccion,
            tr.fecha_transaccion,
            tp.nombre_tptran_tarjeta,
            tr.monto_transaccion,
            cl.cod_tipo_cliente,
            SUM(tr.monto_transaccion)
                OVER (PARTITION BY cl.numrun) AS monto_anual_total
        FROM cliente cl
        JOIN tarjeta_cliente tc
            ON cl.numrun = tc.numrun
        JOIN transaccion_tarjeta_cliente tr
            ON tc.nro_tarjeta = tr.nro_tarjeta
        JOIN tipo_transaccion_tarjeta tp
            ON tr.cod_tptran_tarjeta = tp.cod_tptran_tarjeta
        WHERE EXTRACT(YEAR FROM tr.fecha_transaccion) = v_anno_proc
        ORDER BY tr.fecha_transaccion,
                 cl.numrun,
                 tr.nro_transaccion;

    ------------------------------------------------
    -- recorrido del cursor
    
    LOOP
        FETCH v_cur_detalle INTO v_reg;
        EXIT WHEN v_cur_detalle%NOTFOUND;

        ------------------------------------------------
        -- cálculo de punto base
        
        v_puntos_calc :=
            FLOOR(v_reg.monto_transaccion / 100000) * v_puntos(1);

        ------------------------------------------------
        -- cálculo de punto extra
        -- 3 = dueña de casa | 4 = pensionado
        
        IF v_reg.cod_tipo_cliente IN (3, 4) THEN
            IF v_reg.monto_anual_total BETWEEN :b_tramo_1 AND :b_tramo_2 THEN
                v_puntos_calc :=
                    v_puntos_calc +
                    FLOOR(v_reg.monto_transaccion / 100000) * v_puntos(2);

            ELSIF v_reg.monto_anual_total BETWEEN (:b_tramo_2 + 1) AND :b_tramo_3 THEN
                v_puntos_calc :=
                    v_puntos_calc +
                    FLOOR(v_reg.monto_transaccion / 100000) * v_puntos(3);

            ELSIF v_reg.monto_anual_total > :b_tramo_3 THEN
                v_puntos_calc :=
                    v_puntos_calc +
                    FLOOR(v_reg.monto_transaccion / 100000) * v_puntos(4);
            END IF;
        END IF;

        ------------------------------------------------
        -- inserción en tabla detalle
        
        INSERT INTO detalle_puntos_tarjeta_catb (
            numrun,
            dvrun,
            nro_tarjeta,
            nro_transaccion,
            fecha_transaccion,
            tipo_transaccion,
            monto_transaccion,
            puntos_allthebest
        ) VALUES (
            v_reg.numrun,
            v_reg.dvrun,
            v_reg.nro_tarjeta,
            v_reg.nro_transaccion,
            v_reg.fecha_transaccion,
            v_reg.tipo_transaccion,
            v_reg.monto_transaccion,
            v_puntos_calc
        );

        v_cont := v_cont + 1;
    END LOOP;
    CLOSE v_cur_detalle;

    ------------------------------------------------
    -- generación del resumen mensual
    
    INSERT INTO resumen_puntos_tarjeta_catb
    SELECT
        TO_CHAR(fecha_transaccion, 'MMYYYY'),
        SUM(CASE WHEN tipo_transaccion LIKE 'Compra%'
                 THEN monto_transaccion ELSE 0 END),
        SUM(CASE WHEN tipo_transaccion LIKE 'Compra%'
                 THEN puntos_allthebest ELSE 0 END),
        SUM(CASE WHEN tipo_transaccion = 'Avance en Efectivo'
                 THEN monto_transaccion ELSE 0 END),
        SUM(CASE WHEN tipo_transaccion = 'Avance en Efectivo'
                 THEN puntos_allthebest ELSE 0 END),
        SUM(CASE WHEN tipo_transaccion = 'Súper Avance en Efectivo'
                 THEN monto_transaccion ELSE 0 END),
        SUM(CASE WHEN tipo_transaccion = 'Súper Avance en Efectivo'
                 THEN puntos_allthebest ELSE 0 END)
    FROM detalle_puntos_tarjeta_catb
    GROUP BY TO_CHAR(fecha_transaccion, 'MMYYYY')
    ORDER BY 1;

    DBMS_OUTPUT.PUT_LINE('------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('PROCESO FINALIZADO CON ÉXITO');
    DBMS_OUTPUT.PUT_LINE('TOTAL DE REGISTROS PROCESADOS: ' || v_cont);
    DBMS_OUTPUT.PUT_LINE('------------------------------------------');

    COMMIT;
END;
/

-----------------------------------------------
-- CASO 2 – APORTE SBIF
-----------------------------------------------

SET SERVEROUTPUT ON;

DECLARE
    ------------------------------------------------
    -- cursor 1: avances y súper avances del año actual
    
    CURSOR c_trans(p_anno NUMBER) IS
        SELECT
            cl.numrun,
            cl.dvrun,
            tc.nro_tarjeta,
            tr.nro_transaccion,
            tr.fecha_transaccion,
            tp.nombre_tptran_tarjeta AS tipo_transaccion,
            tr.monto_transaccion
        FROM cliente cl
        JOIN tarjeta_cliente tc
            ON cl.numrun = tc.numrun
        JOIN transaccion_tarjeta_cliente tr
            ON tc.nro_tarjeta = tr.nro_tarjeta
        JOIN tipo_transaccion_tarjeta tp
            ON tr.cod_tptran_tarjeta = tp.cod_tptran_tarjeta
        WHERE EXTRACT(YEAR FROM tr.fecha_transaccion) = p_anno
          AND tp.nombre_tptran_tarjeta IN (
                'Avance en Efectivo',
                'Súper Avance en Efectivo'
          )
        ORDER BY tr.fecha_transaccion, cl.numrun;

    ------------------------------------------------
    -- cursor 2: tramos de aporte sbif (con parámetro)
    
    CURSOR c_tramo(p_monto NUMBER) IS
        SELECT porc_aporte_sbif
        FROM tramo_aporte_sbif
        WHERE p_monto BETWEEN tramo_inf_av_sav
                          AND tramo_sup_av_sav;

    ------------------------------------------------
    -- REGISTRO PL/SQL
    ------------------------------------------------
    v_reg c_trans%ROWTYPE;

    ------------------------------------------------
    -- variables de control
    
    v_anno_actual NUMBER := EXTRACT(YEAR FROM SYSDATE);
    v_porcentaje  NUMBER := 0;
    v_aporte      NUMBER := 0;
    v_cont        NUMBER := 0;

BEGIN
    DBMS_OUTPUT.PUT_LINE('------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('INICIANDO PROCESO APORTE SBIF');
    DBMS_OUTPUT.PUT_LINE('AÑO PROCESADO: ' || v_anno_actual);
    DBMS_OUTPUT.PUT_LINE('------------------------------------------');

    ------------------------------------------------
    -- limpieza de tablas
    
    EXECUTE IMMEDIATE 'TRUNCATE TABLE detalle_aporte_sbif';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE resumen_aporte_sbif';

    ------------------------------------------------
    -- procesamiento de transacciones
    
    OPEN c_trans(v_anno_actual);
    LOOP
        FETCH c_trans INTO v_reg;
        EXIT WHEN c_trans%NOTFOUND;

        v_porcentaje := 0;

        OPEN c_tramo(v_reg.monto_transaccion);
        FETCH c_tramo INTO v_porcentaje;
        IF c_tramo%NOTFOUND THEN
            v_porcentaje := 0;
        END IF;
        CLOSE c_tramo;

        v_aporte :=
            ROUND(v_reg.monto_transaccion * (v_porcentaje / 100));

        INSERT INTO detalle_aporte_sbif (
            numrun,
            dvrun,
            nro_tarjeta,
            nro_transaccion,
            fecha_transaccion,
            tipo_transaccion,
            monto_transaccion,
            aporte_sbif
        ) VALUES (
            v_reg.numrun,
            v_reg.dvrun,
            v_reg.nro_tarjeta,
            v_reg.nro_transaccion,
            v_reg.fecha_transaccion,
            v_reg.tipo_transaccion,
            v_reg.monto_transaccion,
            v_aporte
        );

        v_cont := v_cont + 1;
    END LOOP;
    CLOSE c_trans;

    DBMS_OUTPUT.PUT_LINE(
        'TOTAL DE TRANSACCIONES PROCESADAS: ' || v_cont
    );

    ------------------------------------------------
    -- resumen mensual
    
    INSERT INTO resumen_aporte_sbif
    SELECT
        TO_CHAR(fecha_transaccion, 'MMYYYY'),
        tipo_transaccion,
        SUM(monto_transaccion),
        SUM(aporte_sbif)
    FROM detalle_aporte_sbif
    GROUP BY
        TO_CHAR(fecha_transaccion, 'MMYYYY'),
        tipo_transaccion
    ORDER BY 1, 2;

    DBMS_OUTPUT.PUT_LINE('------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('PROCESO SBIF FINALIZADO CON ÉXITO');
    DBMS_OUTPUT.PUT_LINE('------------------------------------------');

    COMMIT;
END;
/

--------------------------------------------------
-- consultas finales de los casos 

-- CASO 1
-- detalle puntos

SELECT
    numrun,
    dvrun,
    nro_tarjeta,
    nro_transaccion,
    fecha_transaccion,
    tipo_transaccion,
    monto_transaccion,
    puntos_allthebest
FROM detalle_puntos_tarjeta_catb
ORDER BY
    fecha_transaccion,
    numrun,
    nro_transaccion;
---------------------------------
-- resumen mensual de puntos
SELECT
    mes_anno,
    monto_total_compras,
    total_puntos_compras,
    monto_total_avances,
    total_puntos_avances,
    monto_total_savances,
    total_puntos_savances
FROM resumen_puntos_tarjeta_catb
ORDER BY mes_anno;


-- CASO 2
-- detalle de aportes SBIF
SELECT
    numrun,
    dvrun,
    nro_tarjeta,
    nro_transaccion,
    fecha_transaccion,
    tipo_transaccion,
    monto_transaccion,
    aporte_sbif
FROM detalle_aporte_sbif
ORDER BY
    fecha_transaccion,
    numrun;
-----------------------------------------------
-- resumen aporte SBIF
SELECT
    mes_anno,
    tipo_transaccion,
    monto_total_transacciones,
    aporte_total_abif
FROM resumen_aporte_sbif
ORDER BY
    mes_anno,
    tipo_transaccion;
