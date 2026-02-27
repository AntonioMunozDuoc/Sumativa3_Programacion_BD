--------------------------------------------------------
--  CASO 1
--------------------------------------------------------

-- TRIGGER 
CREATE OR REPLACE TRIGGER trg_actualizar_total_consumos
AFTER INSERT OR UPDATE OR DELETE ON consumo
FOR EACH ROW

BEGIN
    -- INSERT
    IF INSERTING THEN
        UPDATE total_consumos
        SET monto_consumos = monto_consumos + :NEW.monto
        WHERE id_huesped = :NEW.id_huesped;

        /*SI EL HUESPED NO EXISTE EN LA TABLA DE TOTALES, SE CREA EL REGISTRO INICIAL*/
        IF SQL%ROWCOUNT = 0 THEN
            INSERT INTO total_consumos (id_huesped, monto_consumos)
            VALUES (:NEW.id_huesped, :NEW.monto);
        END IF;
        
    -- UPDATE
    ELSIF UPDATING THEN
        UPDATE total_consumos
        SET monto_consumos = monto_consumos + (:NEW.monto - :OLD.monto)
        WHERE id_huesped = :NEW.id_huesped;

    -- DELETE
    ELSIF DELETING THEN
        UPDATE total_consumos
        SET monto_consumos = monto_consumos - :OLD.monto
        WHERE id_huesped = :OLD.id_huesped;
    END IF;
END;
/

BEGIN
    --INSERCION DE UN NUEVO CONSUMO
    INSERT INTO consumo
    VALUES (
        /*SUBCONSULTA PARA OBTENER EL ULTIMO ID DECONSUMO AGREGADO EN LA TABLA*/ 
        (SELECT MAX(id_consumo) + 1 FROM consumo), 
        1587, 340006, 150);

    -- DELETE DE UN CONSUMO YA EXISTENTE
    DELETE FROM consumo
    WHERE id_consumo = 11473;

    -- UPDATE DE UN CONSUMO YA EXISTENTE
    UPDATE consumo
    SET monto = 95
    WHERE id_consumo = 10688;
END;
/



--------------------------------------------------------
--  CASO 2
--------------------------------------------------------


--REQUERIMIENTO 1

CREATE OR REPLACE PACKAGE pkg_pago_tour_huesped IS

    v_total_tours NUMBER := 0 ; /*VARIBLE CON EL GASTO TOTAL EN TOURS POR HUESPED */
    
    FUNCTION fn_monto_total_tours(p_id_huesped NUMBER) /*FUNCION QUE CALCULA EL TOTAL EN TOURS POR HUESPED*/
    RETURN NUMBER;
END pkg_pago_tour_huesped;
/

    /*SE QUE NO ES NECESARIO EN ESTE REQUERIMIENTO VERIFICAR QUE EL ID EXISTA EN LA BASE DE DATOS
    PERO QUERIA DAR MAS ROBUSTES A LA FUNCION, ASI QUE PRIMERO VERIFICARE QUE EL ID QUE SE INGRESE SEA VALIDO
    Y EN CASO DE NO SERLO VOY A CAPTURAR EL ERROR Y LO VOY A REGISTRAR EN LA TABLA CORRESPONDIENTE*/
    
CREATE OR REPLACE PACKAGE BODY pkg_pago_tour_huesped IS
    FUNCTION fn_monto_total_tours(p_id_huesped NUMBER) /*FUNCION QUE CALCULA EL TOTAL EN TOURS POR HUESPED*/
    RETURN NUMBER IS
        v_total NUMBER := 0 ;
        v_id_existe NUMBER;
        v_error_msg   VARCHAR2(300);
    
    BEGIN
    SELECT id_huesped  /*VERIFICA QUE EL ID DE HUESPED EXISTE EN LA TABLA HUESPED*/
    INTO v_id_existe
    FROM huesped
    WHERE id_huesped = p_id_huesped;
    
    SELECT NVL(SUM(t.valor_tour * ht.num_personas), 0) /*CALCULA LA SUMA TOTAL DE LOS TOURS DEL HUESPED*/
    INTO v_total
    FROM huesped_tour ht 
    JOIN tour t ON ht.id_tour = t.id_tour
    WHERE ht.id_huesped = p_id_huesped;
    
    v_total_tours := v_total;
    RETURN v_total;
    
    EXCEPTION 
        WHEN NO_DATA_FOUND THEN
            v_error_msg := SQLERRM;
            INSERT INTO reg_errores
            (id_error, nomsubprograma, msg_error)
            VALUES (
                sq_error.NEXTVAL,
                'pkg_pago_tour_huesped.fn_monto_total_tours',
                v_error_msg); /*EN CASO DE NO EXISTIR EL ID EN LA TABLA HUESPED SE REGISTRA EL ERROR*/
            RETURN 0;
            
        WHEN OTHERS THEN
            v_error_msg := SQLERRM;
            INSERT INTO reg_errores
            (id_error, nomsubprograma, msg_error)
            VALUES (
                sq_error.NEXTVAL,
                'pkg_pago_tour_huesped.fn_monto_total_tours',
                v_error_msg); /*SE REGISTRA CUALQUIER OTRO ERROR*/
        RETURN 0;
    END fn_monto_total_tours;
    
END pkg_pago_tour_huesped;
/


--------------------------------------------------------------------------------------------------
--REQUERIMIENTO 2

CREATE OR REPLACE FUNCTION fn_obtener_agencia_huesped(p_id_huesped NUMBER)
RETURN VARCHAR2
IS
    v_id_agencia VARCHAR2(30);
    v_error_msg   VARCHAR2(300);
    
BEGIN
    SELECT TO_CHAR(a.id_agencia) /*OBTIENE EL ID DE LA AGENCIA ASOCIADA AL HUESPED MEDIANTE UN JOIN*/
    INTO v_id_agencia
    FROM huesped h
    JOIN agencia a ON h.id_agencia = a.id_agencia
    WHERE h.id_huesped = p_id_huesped;
    
    RETURN v_id_agencia;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        v_error_msg := SQLERRM;
        INSERT INTO reg_errores (id_error, nomsubprograma, msg_error)
        VALUES (sq_error.NEXTVAL, 'fn_obtener_agencia_huesped', v_error_msg);
        RETURN 'NO REGISTRA AGENCIA';
        
    WHEN OTHERS THEN
        v_error_msg := SQLERRM;
        INSERT INTO reg_errores (id_error, nomsubprograma, msg_error)
        VALUES (sq_error.NEXTVAL, 'fn_obtener_agencia_huesped', v_error_msg);
        
        RETURN 'NO REGISTRA AGENCIA';
END;
/


CREATE OR REPLACE FUNCTION fn_monto_consumos_huesped(p_id_huesped NUMBER) 
RETURN NUMBER IS
    v_total_consumos NUMBER := 0;
    v_error_msg   VARCHAR2(300);
BEGIN
    SELECT monto_consumos  /*BUSCA EL TOTAL ACUMULADO DE CONSUMOS EN LA TABLA DE TOTALES*/
    INTO v_total_consumos
    FROM total_consumos
    WHERE id_huesped = p_id_huesped;

    RETURN NVL(v_total_consumos, 0);

EXCEPTION
    WHEN NO_DATA_FOUND THEN
           /*SI NO HAY REGISTRO DE CONSUMOS, RETORNAMOS 0 SIN CONSIDERARLO ERROR*/
        RETURN 0;
    WHEN OTHERS THEN
        v_error_msg := SQLERRM;
        INSERT INTO reg_errores (id_error, nomsubprograma, msg_error)
        VALUES (sq_error.NEXTVAL, 'fn_monto_consumos_huesped', v_error_msg);
        RETURN 0;
END;
/


--------------------------------------------------------------------------------------------------
-- REQUERIMIENTO 3

CREATE OR REPLACE PROCEDURE pr_calculo_pagos
(
    p_tipo_cambio NUMBER, /*USARE UNA VARIABLE PARA TIPO DE CAMBIO PARA HACER EL CAMBIO DE PESO A DOLAR
                            DE ESTA FORMA SI VARIA EL PRECIO DEL DOLAR SE PUEDE AJUSTAR AL LLAMAR AL PROCEDIMIENTO
                            SIN LA NECESIDAD DE MODIFICAR EL CODIGO PARA QUE ASI SEA REUTILIZABLE*/
                            
    p_fecha_proceso DATE /*FECHA DEL PROCESO*/
)
IS  
    -- CURSOR PRINCIPAL
    CURSOR c_huespedes IS
        SELECT r.id_huesped,
               h.appat_huesped || ' ' || h.apmat_huesped || ' ' || h.nom_huesped AS nombre,
               MAX(r.estadia) as estadia,
               MAX(hab.tipo_habitacion) as tipo_habitacion,
               SUM(hab.valor_habitacion) as valor_habitacion,
               SUM(hab.valor_minibar) as valor_minibar
        FROM reserva r
        JOIN huesped h ON r.id_huesped = h.id_huesped
        JOIN detalle_reserva dr ON r.id_reserva = dr.id_reserva
        JOIN habitacion hab ON dr.id_habitacion = hab.id_habitacion
        WHERE TRUNC(r.ingreso + r.estadia) <= TRUNC(p_fecha_proceso)
        GROUP BY r.id_huesped, h.appat_huesped, h.apmat_huesped, h.nom_huesped;
    
    --VARIABLES A USAR EN EL PROCESO
    v_valor_personas NUMBER;
    v_alojamiento NUMBER;
    v_consumos NUMBER;
    v_subtotal NUMBER; /*ALOJAMIENTO + PERSONAS + CONSUMOS */
    v_desc_consumos NUMBER := 0; /* DESCUENTO CONSUMOS POR TRAMO */
    v_desc_agencia NUMBER := 0; /*DESCUENTO AGENCIA */
    v_total NUMBER;
    v_pct_tramo NUMBER;
    v_id_agencia VARCHAR2(30); 
    v_nom_agencia VARCHAR2(100);
    v_tours NUMBER;
    v_error_msg VARCHAR2(300);

BEGIN

    EXECUTE IMMEDIATE 'TRUNCATE TABLE detalle_diario_huespedes'; /*LIMPIEZA DE TABLAS*/
    EXECUTE IMMEDIATE 'TRUNCATE TABLE reg_errores';
    
    FOR rec IN c_huespedes LOOP
        BEGIN
            /* DETERMINA CANTIDAD DE PERSONAS SEGÚN CÓDIGO DE HABITACIÓN */
            v_valor_personas :=
                CASE rec.tipo_habitacion
                    WHEN 'S' THEN 1
                    WHEN 'D' THEN 2
                    WHEN 'T' THEN 3
                    WHEN 'C' THEN 4
                    ELSE 1 /*PARA OTROS TIPOS DE HABITACION CONSIDERARE 1 COMO MAX DE HUESPEDES*/
                END;
            v_valor_personas := (35000 / p_tipo_cambio) * v_valor_personas;

           --CALCULO DE ALOJAMIENTO BASE
            v_alojamiento := (rec.valor_habitacion + rec.valor_minibar) * rec.estadia;

           --OBTENCIÓN DE CONSUMOS
            v_consumos := fn_monto_consumos_huesped(rec.id_huesped);

            -- SUBTOTAL SIN DESCUENTOS
            v_subtotal := v_alojamiento + v_valor_personas + v_consumos;

            --CALCULO DE DESCUENTO SÓLO PARA CONSUMOS
            BEGIN
                SELECT pct INTO v_pct_tramo FROM tramos_consumos
                WHERE v_consumos BETWEEN vmin_tramo AND vmax_tramo;
            EXCEPTION WHEN NO_DATA_FOUND THEN 
                v_pct_tramo := 0;
            END;
            v_desc_consumos := (v_consumos * v_pct_tramo);

            -- APLICACIÓN DE DESCUENTO POR AGENCIA SOBRE EL SUBTOTAL
            v_id_agencia := fn_obtener_agencia_huesped(rec.id_huesped);
            
            IF v_id_agencia = TO_CHAR(4) THEN
                v_desc_agencia := v_subtotal * 0.12;
            ELSE
                v_desc_agencia := 0;
            END IF;

            --OBTENCION NOMBRE AGENCIA
            BEGIN
                IF v_id_agencia = 'NO REGISTRA AGENCIA' THEN
                    v_nom_agencia := 'NO REGISTRA AGENCIA';
                ELSE
                    BEGIN
                        SELECT nom_agencia INTO v_nom_agencia 
                        FROM agencia 
                        WHERE id_agencia = TO_NUMBER(v_id_agencia);
                    EXCEPTION 
                        WHEN NO_DATA_FOUND THEN 
                            v_nom_agencia := 'NO REGISTRA AGENCIA';
                        WHEN VALUE_ERROR THEN 
                            -- Por si v_id_agencia trae cualquier otro texto no numérico
                            v_nom_agencia := 'NO REGISTRA AGENCIA';
                        WHEN OTHERS THEN
                            v_nom_agencia := 'ERROR AGENCIA';
                    END;
                END IF;
            END;
            
            -- CALCULO DE TOTAL COSTOS TOURS
            v_tours := pkg_pago_tour_huesped.fn_monto_total_tours(rec.id_huesped);

            --TOTAL CON TODOS LOS DESCUENTOS
            v_total := v_subtotal - v_desc_agencia - v_desc_consumos;

            --INSERCIÓN FINAL EN LA TABLA CON SU RESPECTIVA CONVERSION A DOLARES
            INSERT INTO detalle_diario_huespedes
            VALUES (
                rec.id_huesped,
                rec.nombre,
                v_nom_agencia,
                ROUND(v_alojamiento * p_tipo_cambio),
                ROUND(v_consumos * p_tipo_cambio),
                ROUND(v_tours * p_tipo_cambio),
                ROUND(v_subtotal * p_tipo_cambio),
                ROUND(v_desc_consumos * p_tipo_cambio),
                ROUND(v_desc_agencia * p_tipo_cambio),
                ROUND(v_total * p_tipo_cambio)
            );

        EXCEPTION
            WHEN OTHERS THEN
                v_error_msg := SQLERRM;
                INSERT INTO reg_errores (id_error, nomsubprograma, msg_error)
                VALUES (sq_error.NEXTVAL, 'PR_CALCULO_PAGOS', v_error_msg);
        END;
    END LOOP;
    
    COMMIT;
END;
/

BEGIN
    pr_calculo_pagos(915, SYSDATE);  /*EJECUCION DEL PROCEDIMIENTO*/
END;
/


SELECT * FROM detalle_diario_huespedes;
SELECT * FROM reg_errores;
