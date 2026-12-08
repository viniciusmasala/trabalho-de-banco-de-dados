use bd_estacionamento;

DELIMITER $$
DROP PROCEDURE IF EXISTS sp_registrar_saida_avulso$$
CREATE PROCEDURE sp_registrar_saida_avulso(IN p_id_estadia INT)
BEGIN
    DECLARE v_bruto    DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_pct      DECIMAL(5,2)  DEFAULT 0;
    DECLARE v_desconto DECIMAL(10,2);

    SELECT pv.vl_vaga,
           IF(e.tp_comprovante = TRUE, IFNULL(cv.per_desconto, 0), 0)
      INTO v_bruto, v_pct
    FROM tb_estadia_avulsa e
    JOIN tb_preco_vaga pv ON pv.fk_id_vaga = e.fk_id_vaga AND pv.tp_periodo = e.tp_periodo
    LEFT JOIN tb_convenio cv ON cv.id_convenio = e.fk_id_convenio AND cv.tp_liberado = TRUE
    WHERE e.id_estadia = p_id_estadia AND e.dt_saida IS NULL;

    IF v_bruto IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Estadia inexistente ou já encerrada.';
    END IF;

    SET v_desconto = ROUND(v_bruto * v_pct / 100, 2);

    UPDATE tb_estadia_avulsa
       SET dt_saida    = NOW(),
           vl_bruto    = v_bruto,
           vl_desconto = v_desconto,
           vl_cobrado  = v_bruto - v_desconto
     WHERE id_estadia = p_id_estadia;

    SELECT p_id_estadia AS id_estadia, v_bruto AS valor_bruto,
           v_desconto AS valor_desconto, v_bruto - v_desconto AS valor_cobrado;
END$$

DROP PROCEDURE IF EXISTS sp_total_mes$$
CREATE PROCEDURE sp_total_mes(IN p_mes TINYINT, IN p_ano SMALLINT)
BEGIN
    DECLARE v_ini DATE;
    DECLARE v_fim DATE;

    IF p_mes IS NULL OR p_mes NOT BETWEEN 1 AND 12 OR p_ano IS NULL OR p_ano < 1900 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Mês (1-12) ou ano inválido.';
    END IF;

    SET v_ini = STR_TO_DATE(CONCAT(p_ano, '-', LPAD(p_mes, 2, '0'), '-01'), '%Y-%m-%d');
    SET v_fim = LAST_DAY(v_ini);

    SELECT p_mes AS mes,
           p_ano AS ano,
           t.recebido_contratos,
           t.recebido_avulsos,
           t.recebido_contratos + t.recebido_avulsos AS total_recebido,
           t.a_receber_contratos                     AS total_a_receber
    FROM (
        SELECT
            (SELECT IFNULL(SUM(m.vl_parcela), 0) FROM tb_mensalidade m
              WHERE m.tp_status = 'Pago'
                AND m.dt_pagamento BETWEEN v_ini AND v_fim)           AS recebido_contratos,
            (SELECT IFNULL(SUM(e.vl_cobrado), 0) FROM tb_estadia_avulsa e
              WHERE e.dt_saida >= v_ini
                AND e.dt_saida <  DATE_ADD(v_fim, INTERVAL 1 DAY))    AS recebido_avulsos,
            (SELECT IFNULL(SUM(m.vl_parcela), 0) FROM tb_mensalidade m
              WHERE m.tp_status = 'Pendente'
                AND m.dt_vencimento BETWEEN v_ini AND v_fim)          AS a_receber_contratos
    ) t;
END$$

DROP PROCEDURE IF EXISTS sp_gerar_inadimplentes$$
CREATE PROCEDURE sp_gerar_inadimplentes()
BEGIN
    DECLARE v_ini DATE;
    DECLARE v_fim DATE;

    SET v_ini = DATE_SUB(DATE_FORMAT(CURDATE(), '%Y-%m-01'), INTERVAL 1 MONTH);
    SET v_fim = LAST_DAY(v_ini);

    DROP TEMPORARY TABLE IF EXISTS inadimplentes;
    CREATE TEMPORARY TABLE inadimplentes (
        id_mensalidade  INT           NOT NULL,
        id_contrato     INT           NOT NULL,
        id_cliente      INT           NOT NULL,
        nm_cliente      VARCHAR(100)  NOT NULL,
        documento       CHAR(14)      NULL,
        email_cliente   VARCHAR(120)  NULL,
        telefone        VARCHAR(20)   NULL,
        nm_endereco     VARCHAR(45)   NULL,
        nr_endereco     INT           NULL,
        nr_parcela      TINYINT       NOT NULL,
        dt_vencimento   DATE          NOT NULL,
        vl_devido       DECIMAL(10,2) NOT NULL,
        dias_atraso     INT           NOT NULL,
        PRIMARY KEY (id_mensalidade)
    );

    INSERT INTO inadimplentes
    SELECT m.id_mensalidade, m.fk_id_contrato, cl.id_cliente, cl.nm_cliente,
           IFNULL(cl.cpf_cliente, cl.cnpj_cliente),
           cl.email_cliente, cl.nr_cliente, cl.nm_endereco, cl.nr_endereco,
           m.nr_parcela, m.dt_vencimento, m.vl_parcela,
           DATEDIFF(CURDATE(), m.dt_vencimento)
    FROM tb_mensalidade m
    JOIN tb_contrato c ON c.id_contrato = m.fk_id_contrato
    JOIN tb_cliente cl ON cl.id_cliente = c.fk_id_cliente
    WHERE m.tp_status = 'Pendente'
      AND m.dt_vencimento BETWEEN v_ini AND v_fim;

    SELECT * FROM inadimplentes ORDER BY nm_cliente, dt_vencimento;
END$$

DELIMITER ;
