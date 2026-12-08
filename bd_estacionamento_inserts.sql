
USE estacionamento;

INSERT INTO cliente
    (id_cliente, tipo, nome, documento, telefone, email, logradouro, numero_end, complemento, bairro, cidade, uf, cep)
VALUES
(1, 'REGULAR',  'Maria Souza','11122233344', '11987650001', 'maria.souza@email.com',  'Rua das Flores','120','Centro','São Paulo','SP', '01001000'),
(2, 'REGULAR',  'João Pereira','22233344455', '11987650002', 'joao.pereira@email.com', 'Av. Paulista','900', 'Apto 12', 'Bela Vista','São Paulo','SP', '01310100'),
(3, 'REGULAR',  'Ana Lima','33344455566', '11987650003', 'ana.lima@email.com','Rua Augusta','455','Consolação', 'São Paulo', 'SP', '01305000'),
(4, 'JURIDICO', 'Transportadora Rápida Ltda', '12345678000101', '1133330004', 'contato@rapida.com.br', 'Av. do Estado', '2500', 'Cambuci', 'São Paulo', 'SP', '01516000'),
(5, 'JURIDICO', 'Clínica Vida Saudável Ltda',  '23456789000102', '1133330005', 'adm@vidasaudavel.com.br', 'Rua Vergueiro', '1800', 'Sala 3', 'Liberdade', 'São Paulo', 'SP', '01504001'),
(6, 'JURIDICO', 'Produtora Show Eventos Ltda', '34567890000103', '1133330006', 'eventos@showprod.com.br', 'Rua da Consolação', '77', 'Centro',    'São Paulo', 'SP', '01301000'),
(7, 'AVULSO',   'Carlos Mendes', '11987650007','66766556'),
(8, 'AVULSO',   'Fernanda Rocha', '11987650008','997974650'),
(9, 'AVULSO',   'Roberto Alves', '11987650009','40028922'),
(10, 'AVULSO',   'Juliana Martins', '11987650010','3331244859');

INSERT INTO vaga (id_vaga, numero, ativa) VALUES
(1,1) ,(2,2),(3,3),(4,4),(5,5),(6,6),
(7,7),(8,8),(9,9),(10,10),(11,11),(12,12);

INSERT INTO preco_vaga (id_vaga, periodo, valor) VALUES
(1,'DIURNO',30.00),(1,'PERNOITE',18.00),
(2,'DIURNO',30.00),(2,'PERNOITE',18.00),
(3,'DIURNO',30.00),(3,'PERNOITE',18.00),
(4,'DIURNO',30.00),(4,'PERNOITE',18.00),
(5,'DIURNO',25.00),(5,'PERNOITE',15.00),
(6,'DIURNO',25.00),(6,'PERNOITE',15.00),
(7,'DIURNO',25.00),(7,'PERNOITE',15.00),
(8,'DIURNO',25.00),(8,'PERNOITE',15.00),
(9,'DIURNO',25.00),(9,'PERNOITE',15.00),
(10,'DIURNO',25.00),(10,'PERNOITE',15.00),
(11,'DIURNO',25.00),(11,'PERNOITE',15.00),
(12,'DIURNO',25.00),(12,'PERNOITE',15.00);

INSERT INTO convenio (id_convenio, nome_empresa, cnpj, percentual_desconto, ativo) VALUES
(1, 'Shopping Center Paulista', '45678901000104', 10.00),
(2, 'Hospital Santa Clara',     '56789012000105', 20.00);

INSERT INTO contrato
    (id_contrato, id_cliente, tipo_contrato, nome_evento, data_assinatura, data_inicio, data_fim, forma_pagamento, num_parcelas, valor_total, status)
VALUES
-- C1: regular, 12 parcelas, começou há 3 meses (terá parcela do mês passado em atraso)
(1, 1, 'REGULAR',  NULL, DATE_SUB(CURDATE(), INTERVAL 3 MONTH), DATE_SUB(CURDATE(), INTERVAL 3 MONTH), DATE_ADD(CURDATE(), INTERVAL 9 MONTH), 'PARCELADO', 12, 3600.00, 'ATIVO'),
-- C2: regular, à vista (gera 1 mensalidade já paga)
(2, 2, 'REGULAR',  NULL, DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_ADD(CURDATE(), INTERVAL 5 MONTH), 'A_VISTA',   1, 1500.00, 'ATIVO'),
-- C3: regular, 3 parcelas, começou há 2 meses (2ª parcela do mês passado em atraso)
(3, 3, 'REGULAR',  NULL, DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_SUB(CURDATE(), INTERVAL 2 MONTH), DATE_ADD(CURDATE(), INTERVAL 1 MONTH), 'PARCELADO',  3,  900.00, 'ATIVO'),
-- C4: jurídico, 6 parcelas, 4 vagas
(4, 4, 'JURIDICO', NULL, DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_SUB(CURDATE(), INTERVAL 1 MONTH), DATE_ADD(CURDATE(), INTERVAL 5 MONTH), 'PARCELADO',  6, 7200.00, 'ATIVO'),
-- C5: jurídico, à vista, JÁ ENCERRADO e QUITADO  → será finalizado pela sp_finalizar_contratos
(5, 5, 'JURIDICO', NULL, DATE_SUB(CURDATE(), INTERVAL 8 MONTH), DATE_SUB(CURDATE(), INTERVAL 8 MONTH), DATE_SUB(CURDATE(), INTERVAL 2 MONTH), 'A_VISTA',   1, 2400.00, 'ATIVO'),
-- C6: regular, já encerrado mas com parcela pendente → NÃO será finalizado
(6, 1, 'REGULAR',  NULL, DATE_SUB(CURDATE(), INTERVAL 7 MONTH), DATE_SUB(CURDATE(), INTERVAL 7 MONTH), DATE_SUB(CURDATE(), INTERVAL 1 MONTH), 'PARCELADO',  4,  800.00, 'ATIVO'),
-- C7: locação temporária para evento (10 a 12 dias à frente), à vista
(7, 6, 'EVENTO', 'Show Sertanejo Arena', CURDATE(), DATE_ADD(CURDATE(), INTERVAL 10 DAY), DATE_ADD(CURDATE(), INTERVAL 12 DAY), 'A_VISTA', 1, 4500.00, 'ATIVO');

-- Vagas reservadas em cada contrato (o trigger trg_contrato_vaga_bi valida conflitos)
INSERT INTO contrato_vaga (id_contrato, id_vaga, periodo) VALUES
(1, 1,  'DIURNO'),
(2, 2,  'PERNOITE'),
(3, 4,  'DIURNO'),
(4, 5,  'DIURNO'),
(4, 6,  'DIURNO'),
(4, 7,  'DIURNO'),
(4, 8,  'PERNOITE'),
(5, 9,  'DIURNO'),
(6, 10, 'DIURNO'),
(7, 11, 'DIURNO'), (7, 11, 'PERNOITE'),
(7, 12, 'DIURNO'), (7, 12, 'PERNOITE');

-- C1: pagou parcelas 1 e 2; a 3ª (vencida no mês passado) fica PENDENTE → inadimplente
UPDATE mensalidade SET status = 'PAGO', data_pagamento = data_vencimento
 WHERE id_contrato = 1 AND numero_parcela IN (1, 2);
-- C3: pagou só a 1ª; a 2ª (vencida no mês passado) fica PENDENTE → inadimplente
UPDATE mensalidade SET status = 'PAGO', data_pagamento = data_vencimento
 WHERE id_contrato = 3 AND numero_parcela = 1;
-- C4: pagou a 1ª parcela
UPDATE mensalidade SET status = 'PAGO', data_pagamento = data_vencimento
 WHERE id_contrato = 4 AND numero_parcela = 1;
-- C6: pagou parcelas 1 a 3; a 4ª continua PENDENTE (contrato encerrado, mas não quitado)
UPDATE mensalidade SET status = 'PAGO', data_pagamento = data_vencimento
 WHERE id_contrato = 6 AND numero_parcela IN (1, 2, 3);

-- ---------------------------------------------------------------------
-- Estadias de clientes avulsos
-- ---------------------------------------------------------------------
INSERT INTO estadia_avulsa
    (id_estadia, id_cliente, id_vaga, periodo, placa, id_convenio, comprovante_convenio,
     data_hora_entrada, data_hora_saida, valor_bruto, valor_desconto, valor_cobrado)
VALUES
-- E1: mês passado, convênio 10% com comprovante → 30,00 - 3,00 = 27,00
(1, 7, 3, 'DIURNO', 'ABC1D23', 1, TRUE,
    TIMESTAMP(DATE_SUB(CURDATE(), INTERVAL 1 MONTH), '09:00:00'),
    TIMESTAMP(DATE_SUB(CURDATE(), INTERVAL 1 MONTH), '17:00:00'), 30.00, 3.00, 27.00),
-- E2: mês passado, sem convênio
(2, 8, 3, 'DIURNO', 'DEF2E34', NULL, FALSE,
    TIMESTAMP(DATE_SUB(CURDATE(), INTERVAL 1 MONTH), '10:00:00'),
    TIMESTAMP(DATE_SUB(CURDATE(), INTERVAL 1 MONTH), '16:00:00'), 30.00, 0.00, 30.00);

-- E3 e E4: avulsos ainda estacionados (sem saída) – usados nos testes
INSERT INTO estadia_avulsa
    (id_estadia, id_cliente, id_vaga, periodo, placa, id_convenio, comprovante_convenio, data_hora_entrada)
VALUES
(3, 9,  2, 'DIURNO', 'GHI3F45', NULL, FALSE, DATE_SUB(NOW(), INTERVAL 1 HOUR)),
(4, 10, 3, 'DIURNO', 'JKL4G56', 2,    TRUE,  DATE_SUB(NOW(), INTERVAL 2 HOUR));
