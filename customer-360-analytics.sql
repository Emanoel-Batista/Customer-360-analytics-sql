-- ETAPA 1: Padronização de datas e cálculo de recência (dias desde a transação)


WITH tbtransacoes AS (
    SELECT IdTransacao,
           idCliente,
           qtdePontos,
           datetime(substr(DtCriacao, 1, 19)) as DtCriacao,
           julianday('2025-11-30') - julianday(substr(DtCriacao, 1, 10)) AS diffDate,
           CAST(strftime('%H', dtcriacao) AS INTEGER) AS DtHora
    FROM transacoes
),







-- ETAPA 2: Cálculo do tempo de base do cliente (Tenure)







tbcliente AS (
    SELECT idCliente,
           datetime(substr(DtCriacao, 1, 19)) as DtCriacao,
           julianday('2025-11-30') - julianday(substr(DtCriacao, 1, 10)) AS IdadeBase
    FROM clientes
),






-- ETAPA 3: Agregação de transações e saldo de pontos por janelas temporais







sumariotransacoes AS (
    SELECT idCliente,
           count(IdTransacao) AS transacoesvida,
           count(CASE WHEN diffDate <= 7 THEN IdTransacao END) AS qttransacoes7,
           count(CASE WHEN diffDate <= 14 THEN IdTransacao END) AS qtttransacoes14,
           count(CASE WHEN diffDate <= 28 THEN IdTransacao END) AS qtttransacoes28,
           count(CASE WHEN diffDate <= 56 THEN IdTransacao END) AS qtttransacoes56,
           min(diffDate) AS diasultimatransacao,
           sum(qtdePontos) AS SaldoPontos,
           sum(CASE WHEN QtdePontos > 0 THEN qtdePontos ELSE 0 END) AS PontosPositivosVida,
           sum(CASE WHEN qtdePontos > 0 and diffDate <= 7 THEN qtdePontos ELSE 0 END) as qtdePontosPos7,
           sum(CASE WHEN qtdePontos > 0 and diffDate <= 14 THEN qtdePontos ELSE 0 END) as qtdePontosPos14,
           sum(CASE WHEN qtdePontos > 0 and diffDate <= 28 THEN qtdePontos ELSE 0 END) as qtdePontosPos28,
           sum(CASE WHEN qtdePontos > 0 and diffDate <= 56 THEN qtdePontos ELSE 0 END) as qtdePontosPos56,
           sum(CASE WHEN QtdePontos < 0 THEN qtdePontos ELSE 0 END) AS PontosNegativosVida,
           sum(CASE WHEN qtdePontos < 0 and diffDate <= 7 THEN qtdePontos ELSE 0 END) as qtdePontosNeg7,
           sum(CASE WHEN qtdePontos < 0 and diffDate <= 14 THEN qtdePontos ELSE 0 END) as qtdePontosNeg14,
           sum(CASE WHEN qtdePontos < 0 and diffDate <= 28 THEN qtdePontos ELSE 0 END) as qtdePontosNeg28,
           sum(CASE WHEN qtdePontos < 0 and diffDate <= 56 THEN qtdePontos ELSE 0 END) as qtdePontosNeg56
    FROM tbtransacoes
    GROUP BY idCliente
),






-- ETAPA 4: Cruzamento de transações com a dimensão de produtos








tbtransacao_produto AS (
    SELECT t1.*,
           t3.DescCategoriaProduto,
           t3.DescNomeProduto
    FROM tbtransacoes AS t1
    LEFT JOIN transacao_produto AS t2 ON t1.IdTransacao = t2.IdTransacao
    LEFT JOIN produtos AS t3 ON t2.IdProduto = t3.IdProduto
),






-- ETAPA 5: Contagem de volume de compras por produto e cliente







tbcliente_produto AS (
    SELECT idcliente,
           DescNomeProduto,
           count(*) AS qtdeVida,
           count(CASE WHEN diffDate <= 7 THEN IdTransacao END) AS qtde7dias,
           count(CASE WHEN diffDate <= 14 THEN IdTransacao END) AS qtde14dias,
           count(CASE WHEN diffDate <= 28 THEN IdTransacao END) AS qtde28dias,
           count(CASE WHEN diffDate <= 56 THEN IdTransacao END) AS qtde56dias
    FROM tbtransacao_produto
    GROUP BY idcliente, DescNomeProduto
),





-- ETAPA 6: Definição do ranking de produtos preferidos (Top 1)





tb_cliente_produto_rn AS (
    SELECT idCliente,
           DescNomeProduto,
           row_number() OVER (PARTITION BY idCliente ORDER BY qtdeVida DESC) AS rnVida,
           row_number() OVER (PARTITION BY idCliente ORDER BY qtde7dias DESC) AS rn7dias,
           row_number() OVER (PARTITION BY idCliente ORDER BY qtde14dias DESC) AS rn14dias,
           row_number() OVER (PARTITION BY idCliente ORDER BY qtde28dias DESC) AS rn28dias,
           row_number() OVER (PARTITION BY idCliente ORDER BY qtde56dias DESC) AS rn56dias
    FROM tbcliente_produto
),






-- ETAPA 7: Levantamento de frequência por dia da semana (últimos 28 dias)







tbcliente_dia AS (
    SELECT idCliente, 
           strftime('%w', DtCriacao) AS Dtdia,
           count(*) AS qtdTransacao
    FROM tbtransacoes
    WHERE diffDate <= 28
    GROUP BY idCliente, dtdia
),






-- ETAPA 8: Ranking do dia da semana com maior atividade








tbcliente_dia_rn AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY idCliente ORDER BY qtdTransacao DESC) AS rnDia
    FROM tbcliente_dia
),





-- ETAPA 9: Classificação do consumo por período (Manhã, Tarde, Noite)







tbcliente_periodo AS (
    SELECT IdTransacao,
           idCliente,
           DtCriacao,
           dtHora,
           CASE WHEN dtHora BETWEEN 07 AND 12 THEN 'Manhã'
                WHEN dtHora BETWEEN 13 AND 18 THEN 'Tarde'
                WHEN dtHora BETWEEN 19 AND 23 THEN 'Noite'
                ELSE 'Indefinido' 
           END AS Periodo,
           count(*) AS QtdeTransacoes
    FROM tbtransacoes 
    WHERE diffDate <= 28
    GROUP BY 1, 2 
),





-- ETAPA 10: Ranking do período preferido do cliente




tbcliente_rn AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY idCliente ORDER BY QtdeTransacoes DESC) AS rnPeriodo
    FROM tbcliente_periodo
),



-- ETAPA 11: Consolidação final dos dados (Visão 360 do Cliente)



tbjoin AS (
    SELECT t1.*,
           t2.idadebase,
           t3.DescNomeProduto as ProdutoVida,
           t4.DescNomeProduto as Produto7dias,
           t5.DescNomeProduto as Produto14dias,
           t6.DescNomeProduto as Produto28dias,
           t7.DescNomeProduto as Produto56dias,
           COALESCE(t8.dtdia, -1) as DiaMaisTransacoes28dias,
           COALESCE(t9.periodo, 'Indefinido') as Periodo28dias
    FROM sumariotransacoes AS t1
    LEFT JOIN tbcliente AS t2 ON t1.idCliente = t2.idCliente
    LEFT JOIN tb_cliente_produto_rn AS t3 ON t1.idCliente = t3.idCliente AND t3.rnVida = 1
    LEFT JOIN tb_cliente_produto_rn AS t4 ON t1.idCliente = t4.idCliente AND t4.rn7dias = 1
    LEFT JOIN tb_cliente_produto_rn AS t5 ON t1.idCliente = t5.idCliente AND t5.rn14dias = 1
    LEFT JOIN tb_cliente_produto_rn AS t6 ON t1.idCliente = t6.idCliente AND t6.rn28dias = 1
    LEFT JOIN tb_cliente_produto_rn AS t7 ON t1.idCliente = t7.idCliente AND t7.rn56dias = 1      
    LEFT JOIN tbcliente_dia_rn AS t8 ON t1.idCliente = t8.idCliente AND t8.rnDia = 1   
    LEFT JOIN tbcliente_rn AS t9 ON t1.idCliente = t9.idCliente AND t9.rnPeriodo = 1 
)

-- Seleção final com cálculo de taxa de engajamento



SELECT *,
       1. * qtttransacoes28 / transacoesvida AS engajamento28dias
FROM tbjoin;