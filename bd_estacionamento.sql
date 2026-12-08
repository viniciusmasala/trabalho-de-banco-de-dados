use bd_estacionamento;

DELIMITER $$
DROP FUNCTION IF EXISTS fn_periodo$$
CREATE FUNCTION fn_periodo(p_data_hora DATETIME)
RETURNS VARCHAR(8)
DETERMINISTIC
BEGIN
    IF TIME(p_data_hora) >= '08:00:00' AND TIME(p_data_hora) < '18:00:00' THEN
        RETURN 'Diurno';
    END IF;
    RETURN 'Pernoite';
END$$

DROP PROCEDURE IF EXISTS sp_vagas_disponiveis$$
CREATE PROCEDURE sp_vagas_disponiveis(
    IN p_dt_inicio DATE,
    IN p_dt_fim    DATE,
    IN p_periodo   VARCHAR(8)
)
BEGIN
    IF p_dt_inicio IS NULL OR p_dt_fim IS NULL OR p_dt_fim < p_dt_inicio THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Intervalo de datas inválido.';
    END IF;
    IF p_periodo IS NOT NULL AND p_periodo NOT IN ('Diurno','Pernoite') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Período deve ser Diurno, Pernoite ou NULL.';
    END IF;

    SELECT v.nr_vaga AS numero_vaga,
           pv.tp_periodo AS periodo_disponivel,
           pv.vl_vaga AS valor_diaria
    FROM tb_vaga v
    JOIN tb_preco_vaga pv ON pv.fk_id_vaga = v.id_vaga
    WHERE v.tp_liberado = TRUE
      AND (p_periodo IS NULL OR pv.tp_periodo = p_periodo)
      AND NOT EXISTS (
            SELECT 1
            FROM tb_contrato_vaga cv
            JOIN tb_contrato c ON c.id_contrato = cv.fk_id_contrato
            WHERE cv.fk_id_vaga = v.id_vaga
              AND cv.tp_periodo = pv.tp_periodo
              AND c.tp_status = 'Ativo'
              AND c.dt_inicio <= p_dt_fim
              AND c.dt_fim    >= p_dt_inicio)
      AND (CURDATE() NOT BETWEEN p_dt_inicio AND p_dt_fim
           OR NOT EXISTS (
                SELECT 1 FROM tb_estadia_avulsa e
                WHERE e.fk_id_vaga = v.id_vaga AND e.dt_saida IS NULL))
    ORDER BY v.nr_vaga, pv.tp_periodo;
END$$

DROP TRIGGER IF EXISTS trg_contrato_ai$$
CREATE TRIGGER trg_contrato_ai
AFTER INSERT ON tb_contrato
FOR EACH ROW
BEGIN
    DECLARE v_i     INT DEFAULT 1;
    DECLARE v_base  DECIMAL(10,2);
    DECLARE v_valor DECIMAL(10,2);

    IF NEW.frm_pagamento = 'Vista' THEN
        INSERT INTO tb_mensalidade
            (fk_id_contrato, nr_parcela, vl_parcela, dt_vencimento, dt_pagamento, tp_status)
        VALUES
            (NEW.id_contrato, 1, NEW.vl_total, NEW.dt_assinatura, NEW.dt_assinatura, 'Pago');
    ELSE
        SET v_base = TRUNCATE(NEW.vl_total / NEW.nr_parcelas, 2);
        WHILE v_i <= NEW.nr_parcelas DO
            IF v_i = NEW.nr_parcelas THEN
                SET v_valor = NEW.vl_total - (v_base * (NEW.nr_parcelas - 1));
            ELSE
                SET v_valor = v_base;
            END IF;
            INSERT INTO tb_mensalidade
                (fk_id_contrato, nr_parcela, vl_parcela, dt_vencimento, dt_pagamento, tp_status)
            VALUES
                (NEW.id_contrato, v_i, v_valor,
                 DATE_ADD(NEW.dt_inicio, INTERVAL (v_i - 1) MONTH), NULL, 'Pendente');
            SET v_i = v_i + 1;
        END WHILE;
    END IF;
END$$

DELIMITER ;
