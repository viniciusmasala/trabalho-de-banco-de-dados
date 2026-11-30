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

DROP TRIGGER IF EXISTS trg_contrato_bi$$
CREATE TRIGGER trg_contrato_bi
BEFORE INSERT ON tb_contrato
FOR EACH ROW
BEGIN
    DECLARE v_tipo VARCHAR(10);

    SELECT tp_cliente INTO v_tipo FROM tb_cliente WHERE id_cliente = NEW.fk_id_cliente;

    IF v_tipo IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cliente inexistente.';
    END IF;
    IF v_tipo = 'Avulso' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cliente avulso não pode firmar contrato.';
    END IF;
    IF NEW.tp_contrato <> 'Evento' AND NEW.tp_contrato <> v_tipo THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Tipo do contrato incompatível com o tipo do cliente.';
    END IF;
    IF NEW.dt_fim < NEW.dt_inicio THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Data final anterior à data inicial.';
    END IF;
    IF NEW.vl_total <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Valor total deve ser maior que zero.';
    END IF;
    IF NEW.frm_pagamento = 'Vista' AND NEW.nr_parcelas <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pagamento à vista deve ter 1 parcela.';
    END IF;
    IF NEW.frm_pagamento = 'Parcelado' AND NEW.nr_parcelas < 2 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pagamento parcelado exige 2 ou mais parcelas.';
    END IF;
    IF NEW.tp_contrato = 'Evento'
       AND (NEW.nm_evento IS NULL OR DATEDIFF(NEW.dt_fim, NEW.dt_inicio) > 30) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Contrato de evento exige nome do evento e duração máxima de 30 dias.';
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_contrato_vaga_bi$$
CREATE TRIGGER trg_contrato_vaga_bi
BEFORE INSERT ON tb_contrato_vaga
FOR EACH ROW
BEGIN
    DECLARE v_ini DATE;
    DECLARE v_fim DATE;
    DECLARE v_conflitos INT DEFAULT 0;

    IF NOT EXISTS (SELECT 1 FROM tb_vaga WHERE id_vaga = NEW.fk_id_vaga AND tp_liberado = TRUE) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Vaga não liberada.';
    END IF;

    SELECT dt_inicio, dt_fim INTO v_ini, v_fim
    FROM tb_contrato WHERE id_contrato = NEW.fk_id_contrato;

    SELECT COUNT(*) INTO v_conflitos
    FROM tb_contrato_vaga cv
    JOIN tb_contrato c ON c.id_contrato = cv.fk_id_contrato
    WHERE cv.fk_id_vaga = NEW.fk_id_vaga
      AND cv.tp_periodo = NEW.tp_periodo
      AND cv.fk_id_contrato <> NEW.fk_id_contrato
      AND c.tp_status = 'Ativo'
      AND c.dt_inicio <= v_fim
      AND c.dt_fim    >= v_ini;

    IF v_conflitos > 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Vaga já reservada nesse período por outro contrato ativo.';
    END IF;
END$$

DROP PROCEDURE IF EXISTS sp_proxima_vaga_avulso$$
CREATE PROCEDURE sp_proxima_vaga_avulso()
BEGIN
    DECLARE v_periodo VARCHAR(8);
    DECLARE v_numero  INT DEFAULT NULL;
    DECLARE v_valor   DECIMAL(10,2) DEFAULT NULL;

    SET v_periodo = fn_periodo(NOW());

    SELECT v.nr_vaga, pv.vl_vaga INTO v_numero, v_valor
    FROM tb_vaga v
    JOIN tb_preco_vaga pv ON pv.fk_id_vaga = v.id_vaga AND pv.tp_periodo = v_periodo
    WHERE v.tp_liberado = TRUE
      AND NOT EXISTS (
            SELECT 1
            FROM tb_contrato_vaga cv
            JOIN tb_contrato c ON c.id_contrato = cv.fk_id_contrato
            WHERE cv.fk_id_vaga = v.id_vaga
              AND cv.tp_periodo = v_periodo
              AND c.tp_status = 'Ativo'
              AND CURDATE() BETWEEN c.dt_inicio AND c.dt_fim)
      AND NOT EXISTS (
            SELECT 1 FROM tb_estadia_avulsa e
            WHERE e.fk_id_vaga = v.id_vaga AND e.dt_saida IS NULL)
    ORDER BY v.nr_vaga
    LIMIT 1;

    IF v_numero IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Nenhuma vaga disponível no momento.';
    END IF;

    SELECT v_numero AS proxima_vaga, v_periodo AS periodo, v_valor AS valor_diaria;
END$$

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

DROP PROCEDURE IF EXISTS sp_finalizar_contratos$$
CREATE PROCEDURE sp_finalizar_contratos()
BEGIN
    DECLARE v_qtd INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    INSERT INTO tb_contratos_finalizados (id_contrato, fk_id_cliente, tp_contrato, nm_evento, dt_assinatura, dt_inicio, dt_fim, frm_pagamento, nr_parcelas, vl_total, vl_total_pago, qt_vagas)
    SELECT c.id_contrato, c.fk_id_cliente, c.tp_contrato, c.nm_evento, c.dt_assinatura, c.dt_inicio, c.dt_fim, c.frm_pagamento, c.nr_parcelas, c.vl_total,
    
           (SELECT IFNULL(SUM(m.vl_parcela), 0) FROM tb_mensalidade m
           
             WHERE m.fk_id_contrato = c.id_contrato AND m.tp_status = 'Pago'),
             
           (SELECT COUNT(*) FROM tb_contrato_vaga cv WHERE cv.fk_id_contrato = c.id_contrato)
           
    FROM tb_contrato c
    WHERE (c.tp_status = 'Encerrado' OR c.dt_fim < CURDATE())
    
      AND NOT EXISTS (SELECT 1 FROM tb_mensalidade m
                      WHERE m.fk_id_contrato = c.id_contrato AND m.tp_status <> 'Pago')
      AND NOT EXISTS (SELECT 1 FROM tb_contratos_finalizados f
                      WHERE f.id_contrato = c.id_contrato);

    DELETE FROM tb_mensalidade
     WHERE fk_id_contrato IN (SELECT id_contrato FROM tb_contratos_finalizados);
     
    DELETE FROM tb_contrato_vaga
     WHERE fk_id_contrato IN (SELECT id_contrato FROM tb_contratos_finalizados);
     
    DELETE FROM tb_contrato
     WHERE id_contrato IN (SELECT id_contrato FROM tb_contratos_finalizados);
     
    SET v_qtd = ROW_COUNT();

    COMMIT;

    SELECT v_qtd AS contratos_finalizados_e_excluidos;
END$$

DROP TRIGGER IF EXISTS trg_preco_vaga_au$$
CREATE TRIGGER trg_preco_vaga_au
AFTER UPDATE ON tb_preco_vaga
FOR EACH ROW
BEGIN
    IF NOT (OLD.vl_vaga <=> NEW.vl_vaga) THEN
        INSERT INTO tb_historico_precos
            (fk_id_vaga, tp_periodo, dt_alteracao, vl_preco_antigo, vl_preco_novo, nm_usuario)
        VALUES
            (OLD.fk_id_vaga, OLD.tp_periodo, NOW(), OLD.vl_vaga, NEW.vl_vaga, USER());
    END IF;
END$$

DELIMITER ;
