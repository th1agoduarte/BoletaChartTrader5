# BoletaChartTrader5

Boleta de negociação com *chart trading* para **MetaTrader 5**, escrita em MQL5 (Expert Advisor). Versão atual: **2.41**.

Inclui também o **Relatório de Performance** (`RelatorioPerformance.mq5`, indicador), com resumo estatístico, lista de operações e gráficos. Veja a seção [Relatório de Performance](#relatório-de-performance).

E o **Radar** (`RadarAtivos.mq5`, EA que não opera): você escolhe o dia e o horário e ele mostra os melhores ativos, com os pregões das bolsas (EUA, Europa, Japão, China, Hong Kong, Coreia, Austrália). Também tem um mapa de horários por ativo e **alertas** na tela, com som e por push no celular. Veja a seção [Radar de Ativos](#radar-de-ativos-e-alertas).

- **Shift + clique** no gráfico compra e **Ctrl + clique** vende. A ordem vira limite ou stop conforme o lado do preço.
- Ao segurar Shift ou Ctrl, aparece uma **prévia** com as linhas de entrada, stop e alvo da estratégia e o **valor em dinheiro** de cada uma, calculado pela quantidade.
- A ordem pendente já sai com **stop e alvo**. As linhas ficam no gráfico e podem ser **arrastadas** para mudar.
- Cada linha de stop e alvo, de ordem pendente ou de posição aberta, mostra o **preço e o valor em dinheiro**.
- **Ponto de Cobertura**: linha no preço em que o resultado no ativo volta a zero, com o lucro ou prejuízo e a distância até ela. Pode ser **acumulada** desde uma data (padrão) ou só do dia.
- **Custos** do dia (comissão, taxas e swap), resultado **líquido** e custo do **spread** antes de enviar a ordem.
- **Estratégias** de stop e alvo, salvas em arquivo.
- **Painel** com conta, status do servidor e do mercado, total financeiro, margem da ordem, resultado e margem da conta. Pode ser minimizado.
- **Tela ⚙** para tamanho de fonte, cores, espessuras e estilos.
- Funciona em conta **netting** (B3) e **hedge** (forex/CFD).
- **Relatório de Performance** em outra janela, que pode ficar no mesmo gráfico da boleta.
- **Radar de ativos**: melhores ativos por dia e horário, pregões das bolsas do mundo e alertas.

## Painel

| Parte | O que faz |
|---|---|
| Topo | Data e hora do servidor, **⚙** (cores, fontes e espessuras) e **– / +** (minimizar e restaurar). Fica **vermelho** com "ALGO TRADING DESLIGADO" quando o MT5 não permite que o EA opere. |
| Servidor | ● Conectado · ping em ms, ou ● Desconectado. Passando o mouse, aparece o nome do servidor. |
| Mercado | ● Mercado aberto ou fechado, conforme a sessão de negociação do ativo. |
| Conta + cadeado | Conta conectada (Demo/Real, número, Hedge/Netting). O **cadeado** trava o envio de qualquer ordem: verde e aberto, liberado; vermelho e fechado, travado. |
| Estrat. | Lista de estratégias (`<Nenhuma>` = sem stop/alvo). O **+** abre o editor (Nome, Stop, Alvo, Salvar, Excluir). |
| Preço | Acompanha o mercado até você mexer no campo. As setinhas andam 1 tick. |
| Qtd / 1 2 3 | Começa no lote mínimo. As setinhas andam um passo de lote. Os botões 1/2/3 valem 1×, 2× e 3× o lote mínimo (configurável). |
| Total | Valor financeiro da ordem: preço × qtd × valor do ponto. |
| Margem | Margem exigida para essa quantidade. |
| Spread | Custo do spread para essa quantidade a mercado. Passando o mouse, aparece em points. |
| C/V Limite | Ordem limite no preço da boleta, já com o stop e o alvo da estratégia. |
| C/V Mercado | Ordem a mercado. O stop e o alvo da estratégia entram logo após a execução. |
| Cancel Ord. / Inverter | Cancela as ordens pendentes do ativo / vira a posição. |
| Zerar | Fecha a posição do ativo. Não cancela ordens. |
| Cancelar ordens + Zerar | Faz as duas coisas. |
| Resultado ($ / %) | Linhas descritas abaixo. O % é sobre o saldo da conta. |

### Resultado

| Linha | O que mostra |
|---|---|
| Qtd | Posição líquida (negativa = vendido). |
| Res. Aberto | Resultado da posição aberta, só pela variação de preço. |
| Res. do Dia | Resultado já realizado hoje no ativo, só pela variação de preço. |
| Médio | Preço médio da posição. |
| Total | Res. Aberto + Res. do Dia (bruto). |
| Custos | Comissão + taxas + swap de hoje no ativo. Passando o mouse, aparece o detalhe. |
| Líquido | Total + Custos. |
| Cobertura | Preço do Ponto de Cobertura. |
| Margem usada / livre / nível | Margem da conta. |

## Chart trading (Shift / Ctrl)

1. Escolha a estratégia e a quantidade no painel.
2. Segure **Shift** (compra) ou **Ctrl** (venda) e mova o mouse sobre o gráfico. A prévia mostra:
   - **entrada**, por exemplo `COMPRA LIMITE 0,01 @ 46515.00`;
   - **stop**, por exemplo `STOP 46365.00   US$ -1,50`;
   - **alvo**, por exemplo `ALVO 46815.00   +US$ 3,00`.
3. **Clique** para enviar.
   - **Compra:** abaixo do preço vira limite; acima vira stop.
   - **Venda:** acima do preço vira limite; abaixo vira stop.
4. A ordem fica pendurada com as linhas de **stop e alvo**, cada uma com o valor em dinheiro. **Arraste as linhas** para mudar os níveis. O valor se atualiza depois de soltar.
5. Quando a ordem executa, a posição **herda o stop e o alvo**, inclusive o que você arrastou. As linhas continuam mostrando os valores.

O Shift/Ctrl + clique não funciona sobre o painel, com o cadeado fechado, ou com o parâmetro *Shift/Ctrl + clique ligado* desativado.

## Ponto de Cobertura

É o preço em que o resultado do dia no ativo, somando o realizado e o aberto, volta a zero:

```
Realizado_dia + Σ sinal·lotes·(P − preço_entrada) · valor_ponto = 0

P = (Σ sinal·lotes·preço_entrada − Realizado_dia / valor_ponto) / Σ sinal·lotes
```

O sinal é +1 para comprado e −1 para vendido. O valor do ponto vem do próprio ativo, já na moeda da conta.

Exemplo no WIN (R$ 0,20 por ponto por contrato): você vende 2 a 120.000 e recompra 1 a 119.800, realizando R$ 40. Fica vendido em 1 a 120.000, e a Cobertura fica em **120.200**.

No gráfico, a linha mostra o preço acima dela. Abaixo, mostra o resultado do dia e a distância do preço atual até a cobertura, por exemplo `Dia +US$ 1,31   (140 points)`.

- **No lucro**, a distância é a folga: quanto o mercado pode voltar antes de zerar o dia.
- **No prejuízo**, é quanto o preço precisa andar a seu favor para você empatar.

### Acumulada ou do dia

Por padrão a Cobertura é **acumulada**: o "Realizado" da fórmula é todo o resultado realizado no ativo desde uma data de início, não só o do dia. Assim, um prejuízo de ontem continua sendo cobrado no preço de empate de hoje.

- **Data de início**: o parâmetro *Acumulada: somar o realizado a partir de*. O padrão, 1970.01.01, soma todo o histórico do ativo na conta.
- **Botão ↺**, ao lado de "Cobertura" no painel: recomeça a contagem a partir de agora, por exemplo depois de fechar um ciclo de operações. Vale o mais recente entre a data do parâmetro e o último ↺. Ele fica salvo por conta e ativo na variável global `BLT_cobini_<conta>_<ativo>` (F3). Para desfazer um ↺, apague essa variável.
- Passe o mouse sobre o valor da Cobertura para ver desde quando ela está somando e quanto já foi realizado.
- No gráfico, o rótulo abaixo da linha passa a mostrar `Acum. +US$ ...` em vez de `Dia ...`.
- As linhas *Res. do Dia*, *Total*, *Custos* e *Líquido* do painel continuam sendo **do dia**.

Para voltar ao comportamento antigo, mude o parâmetro *Cobertura* para **Do dia**.

Por padrão, a Cobertura **não** considera os custos. Com o parâmetro *incluir custos na Cobertura* ligado, ela passa a marcar o empate **líquido**, já pagando comissão, taxas e swap, e o rótulo mostra o resultado líquido.

> Os custos são os que a corretora lança no MT5 (comissão, taxa e swap de cada negócio). Se a corretora não lança corretagem ou emolumentos no MT5, eles não aparecem.

## Estratégias

Cada estratégia tem **Stop** e **Alvo** (0 = sem). A unidade é definida no parâmetro *Unidade do stop/alvo*:

- *Pontos de preço*: use para WIN e WDO;
- *Ticks*;
- *Points* do MT5: use no forex. É o padrão.

Como o stop e o alvo são aplicados:

- **Ordem pendente** (Shift/Ctrl + clique ou C/V Limite): sai com o stop e o alvo calculados sobre o preço da ordem.
- **Ordem a mercado:** o stop e o alvo entram logo após a execução, calculados sobre o preço executado.
- **Netting:** ao **aumentar** a posição, eles são recalculados sobre o novo preço médio. Ao **abrir** uma posição que já veio com stop e alvo da ordem, os níveis são mantidos, inclusive se você os arrastou.
- **Hedge:** uma vez em cada posição nova que ainda não tenha stop e alvo.

As estratégias ficam salvas em `MQL5/Files/BoletaEstrategias.txt`. Na primeira vez, é criada a estratégia "Padrão" (150/300).

## Cores, fontes e espessuras (⚙)

**Fontes:**

- **Fonte do painel** (7 a 16, padrão 9): aumenta ou diminui a boleta inteira. Botões, campos e espaçamentos crescem junto.
- **Fonte do gráfico** (6 a 16, padrão 8): tamanho dos textos no gráfico (Cobertura, prévia e valores de stop e alvo).

**Linhas e botões.** Itens configuráveis:

- Cobertura;
- prévia de entrada de compra e de venda;
- stop e alvo: cor das linhas da prévia e dos valores mostrados nas linhas;
- botões de compra e de venda;
- linhas de stop/alvo desenhadas pelo próprio MT5.

Como mudar:

- Clique na **cor** para abrir uma paleta de 20 cores.
- Use **– / +** para a espessura (1 a 5).
- Clique no **estilo** para alternar entre sólida, tracejada, pontilhada e as demais.

As mudanças são salvas na hora em `MQL5/Files/BoletaConfig.txt`. O botão **Padrão** restaura tudo.

> O MT5 só desenha espessura maior que 1 em linha **sólida**.

## Relatório de Performance

Indicador `RelatorioPerformance.mq5`. Abre uma janela por cima do gráfico com o desempenho da conta, no estilo do relatório do Profit. O indicador não envia ordens, por isso pode ficar no mesmo gráfico da boleta. Shift/Ctrl + clique em cima da janela do relatório não vira ordem.

**Filtros** (linha de cima):

- **Conta**: a conta conectada no MT5.
- **Ativo**: *Todos Ativos* ou um ativo específico. A lista traz os ativos que têm operações no histórico.
- **Período**: Hoje, Semanal, 30 Dias, Mensal, 3 Meses, Trimestral, 6 Meses, Semestre, ano atual, 12 Meses, Tudo e Personalizado. As datas do Personalizado ficam nos parâmetros do indicador.

A **faixa de totais** mostra Resultado Total, Lucro Bruto, Prejuízo Bruto, Operações, % de Vencedoras, Custos e Comissões.

**O que conta como operação**: do momento em que a posição sai do zero até ela voltar a zero.

- Em conta **netting**, cada ativo é acompanhado separadamente. Aumentos de posição entram na mesma operação, e nesse caso a coluna *Médio* mostra "Sim". Uma virada de mão fecha uma operação e abre outra.
- Em conta **hedge**, cada posição é uma operação.
- Só entram operações **encerradas**, dentro do período. O que vale é a data de fechamento.

### Abas

| Aba | Conteúdo |
|---|---|
| Resumo | Saldo líquido e bruto, lucro e prejuízo bruto, fator de lucro, custos, nº de operações, vencedoras, perdedoras e zeradas, médias, maior operação, maiores sequências, tempos médios, máximo de contratos, patrimônio necessário, retorno, % do tempo posicionado, patrimônio máximo e declínio máximo (topo ao fundo e trade a trade). |
| Operações | Tabela com Ativo, Abertura, Fechamento, Duração, Qtd (C = começou comprado, V = começou vendido), preço médio de compra e de venda, Médio, Res. Bruto, Res. (pts), Custos, Res. Líquido e Acumulado. Clique no cabeçalho para ordenar. Role com a roda do mouse ou com a barra. |
| Gráficos | Patrimônio (resultado acumulado), resultado por operação, por ativo, por período (dia ou mês) e por horário de entrada. |

### Definições

- **Res. Bruto** = lucro do MT5 (`DEAL_PROFIT`). **Custos** = comissão + taxas + swap. **Res. Líquido** = bruto + custos.
- **Vencedoras e perdedoras** são classificadas pelo resultado bruto. O acumulado, o patrimônio e o drawdown usam o líquido.
- **Res. (pts)** = (preço médio de venda − preço médio de compra) ÷ *point* do ativo.
- **Patrimônio Necessário** = maior valor nocional de uma operação (qtd × preço × valor do ponto).
- **Retorno no Capital Inicial** = resultado líquido ÷ patrimônio necessário.
- **Declínio Máximo (Topo ao Fundo)** = maior queda do resultado acumulado a partir de um topo. **Declínio Máximo (Trade a Trade)** = maior operação perdedora.

### Uso

- Para mover a janela, arraste pela barra de título. Para mudar o tamanho, arraste o canto inferior direito.
- **—** minimiza a janela, e minimizada ela mostra só o resultado. **X** remove o indicador.
- **CSV** grava as operações filtradas em `MQL5/Files/Relatorio_<conta>_<data>.csv`, separado por `;` e com vírgula decimal, pronto para abrir no Excel.
- Posição, tamanho, aba e período ficam salvos por gráfico. Mudar os parâmetros do indicador volta para os valores informados neles.
- O relatório se atualiza sozinho a cada nova execução.

Parâmetros: período inicial, datas do Personalizado, posição, largura, altura e tamanho da fonte (a janela inteira acompanha a escala da fonte).

## Radar de Ativos e alertas

EA `RadarAtivos.mq5`. Ele **não envia ordens**. Como o MT5 aceita só um EA por gráfico, abra um gráfico só para o Radar, de qualquer ativo, e arraste o Radar para ele. É preciso que o EA seja um Expert Advisor, e não um indicador, para enviar push.

Ao ligar, o Radar varre **todos os ativos do servidor**, exceto ações (parâmetro *Quais ativos analisar*), com candles H1 e D1 dos últimos *N* dias (padrão 60). Os *N* melhores (padrão 10) são adicionados à Observação do Mercado. Todos os horários aparecem no **fuso do computador**: o Radar converte o fuso do servidor e o horário de verão de cada bolsa.

### Aba Por horário (principal)

Você escolhe **o dia e as horas**, e o Radar mostra **os melhores ativos para aquela janela**.

- **Dia**: Seg–Sex ou um dia específico. O dia de hoje tem um traço amarelo. **Agora** seleciona hoje, na hora atual e na próxima.
- **Horas**: clique numa hora da régua, ou arraste para escolher um intervalo. Ctrl+clique soma ou tira uma hora. **Dia todo** e **Limpar** também estão disponíveis.
- **Pregões das bolsas**: Sydney, Tóquio, Seul, Xangai, Hong Kong, Europa (Frankfurt/Paris), Londres e Nova York. As barras mostram o horário de cada pregão à vista no seu fuso, já com o horário de verão, e o intervalo de almoço da Ásia. Ao lado do nome aparecem os índices da corretora ligados àquela bolsa; Seul aparece em cinza porque a Tickmill não tem índice da Coreia. A linha amarela marca a hora atual. **Clique numa bolsa** para selecionar o horário do pregão dela (Ctrl+clique soma ao que já está marcado).
- **Ativos no gráfico de horários**: clique nos ativos da tabela, ou arraste um deles até o gráfico, e cada um ganha uma linha embaixo das bolsas, com uma **barra no melhor horário** dele nos dias escolhidos, como os pregões. O melhor horário são as horas de mais movimento do ativo, as 20% mais altas, e um buraco de 1 hora entre elas vira um bloco só. Cabem até 4 ativos: no 5º, sai o mais antigo, e o **×** tira uma linha. Eles ficam salvos em `MQL5/Files/RadarFixados.txt`. **Clique na linha de um ativo** para selecionar o melhor horário dele: a tabela passa a ranquear essa janela. Clicar de novo num ativo que já está no gráfico abre o mapa dele.
- **Filtro**: Todos, Índices, Forex, Metais, Energia, Cripto e Outros.
- **Tabela da janela**: só os ativos que negociam nessa janela. Clique no cabeçalho para ordenar.

| Coluna | Significado |
|---|---|
| Nota | 0 a 10, entre os ativos abertos na janela. Pesos: eficiência 45%, *vs. normal* 30% e direção 25%. Com 3 ou mais operações suas na janela, 30% vem do seu resultado. |
| Mov./hora (pts) | Amplitude média do candle de 1 hora nessa janela. |
| vs. normal | Movimento da janela comparado com a média do próprio ativo. 150% quer dizer que, nessa janela, o ativo se mexe 50% acima do normal dele. |
| Spread méd. | Spread médio nessa janela, em pontos. |
| Eficiência | Mov./hora ÷ spread: quantas vezes o movimento paga o custo. |
| Direção | Média de \|fechamento − abertura\| ÷ amplitude dos candles de 1 hora. Quanto maior, menos vai e volta. |
| Valor/hora lote mín. | Mov./hora em dinheiro no lote mínimo. |
| Aberto | Em quantos % da janela houve negociação. |
| Suas ops / Seu resultado | Suas operações iniciadas nessa janela (12 meses). |

Clique num ativo para selecioná-lo. Depois use **Criar alerta nesta janela** (soma as horas ao alerta do ativo) ou **Ver mapa do ativo**. Clicar duas vezes no ativo também abre o mapa.

### Aba Mapa do ativo

- **Mapa de calor** com os dias da semana × horas. Tem dois modos:
  - **Mercado**: movimento médio da hora, em pontos.
  - **Meu resultado**: soma do resultado das suas operações, pela hora de entrada.
- **Melhores horários**: as 6 melhores células, com o spread médio de cada uma.
- **Atividade por dia**: compara cada dia da semana nas **mesmas horas**, com 100 = normal do ativo. Assim o domingo, que só tem a abertura da Ásia, não fica distorcido.
- Clique nas células para marcar horários. Clicar no nome do dia marca ou desmarca a linha toda. **Marcar melhores horários** seleciona as células dos 20% melhores.
- **Criar / atualizar alerta** grava os horários marcados como alerta do ativo.
- O primeiro candle depois do fim de semana ou de um feriado fica fora das contas, porque a abertura distorce a amplitude.

### Aba Ranking geral

Ranking do período inteiro: nota de 0 a 10, com 65% eficiência e 35% direção, em percentil entre os ativos. Com 5 ou mais operações suas, 30% vem do seu acerto e fator de lucro. Clique num ativo para abrir o mapa dele. **Reanalisar** refaz a varredura.

### Arquivos gerados (`MQL5/Files`)

- `RadarRanking.csv`: o ranking geral, com melhor dia útil, melhores horas e descrição de cada ativo.
- `RadarPorHorario.csv`: para cada dia e hora, as bolsas abertas, os 5 melhores ativos, o melhor índice e o melhor par de forex.

### Aba Alertas

- Opções: **Janela + som no MT5**, **Push no celular**, **Avisar também no fim da janela** e antecedência do aviso (padrão 5 minutos antes).
- O aviso sai no início de cada bloco de horas marcado. Exemplo: "Radar XAUUSD: janela de operação começa às 10:00 (até 12:00). Spread agora 18 (média 22)".
- Cada alerta pode ser ligado e desligado, **testado**, editado no mapa ou excluído.
- Também dá para criar alertas na aba **Por horário**, com o botão **Criar alerta nesta janela**.
- **Push**: no MT5, vá em **Ferramentas → Opções → Notificações**, marque *Ativar notificações push* e informe o **MetaQuotes ID**, que fica no app MetaTrader 5 do celular, em *Configurações → Chat e mensagens*. Use **Testar** para conferir.
- Os alertas só disparam com o MT5 aberto e o Radar no gráfico.
- Os alertas ficam salvos em `MQL5/Files/RadarAlertas.txt`.

## Parâmetros do EA

| Grupo | Parâmetro | Padrão |
|---|---|---|
| Ordens | Quantidade inicial (0 = lote mínimo) | 0 |
| | Botões 1/2/3 (0 = 1×/2×/3× lote mínimo) | 0 |
| | Máximo de lotes (por ordem e na posição) | 5 |
| | Número mágico | 20261206 |
| | Desvio máximo a mercado (points) | 10 |
| | Enviar ordens stop como stop-limite / folga em ticks | não / 2 |
| Estratégias | Unidade do stop/alvo | Points do MT5 |
| | Stop/Alvo da estratégia "Padrão" (criada na 1ª vez) | 150 / 300 |
| Chart trading | Shift/Ctrl + clique ligado | sim |
| Ponto de Cobertura | Mostrar linha | sim |
| | Cobertura: do dia ou acumulada | acumulada |
| | Acumulada: somar o realizado a partir de | 1970.01.01 (todo o histórico) |
| | Incluir custos (comissão, taxas, swap) na Cobertura | não |
| | Cor e estilo padrão da linha (depois, ajuste na tela ⚙) | dourado / tracejada |
| Painel | Posição X/Y do painel (px) | 10 / 30 |

## Arquivos salvos pela boleta

Ficam em `MQL5/Files/`, dentro da pasta de dados do MT5:

| Arquivo | Conteúdo |
|---|---|
| `BoletaEstrategias.txt` | Estratégias e a que está selecionada. |
| `BoletaConfig.txt` | Cores, espessuras, estilos e tamanhos de fonte. |
| `RadarAlertas.txt` | Alertas do Radar e as opções de aviso. |

O estado minimizado é guardado por gráfico, em uma variável global do terminal.

## Instalação (usuário final)

1. No MT5, abra **Arquivo → Abrir pasta de dados** (*File → Open Data Folder*).
2. Copie `BoletaChartTrading-vX.Y.ex5` para `MQL5/Experts/`. Copie o relatório, `RelatorioPerformance-vX.Y.ex5`, para `MQL5/Indicators/`.
3. No **Navegador** (Ctrl+N), clique com o botão direito em *Expert Advisors* e depois em **Atualizar**. Arraste a boleta para o gráfico.
4. Na aba **Comum** (*Common*), marque **Permitir Algo Trading** (*Allow Algo Trading*).
5. Ligue o botão **Algo Trading** na barra de ferramentas (Ctrl+E). O ícone tem que ficar **verde**. Se ele desligar sozinho, marque *Allow algorithmic trading* em **Tools → Options → Expert Advisors**.
6. Relatório: no Navegador, em *Indicadores*, arraste **RelatorioPerformance** para qualquer gráfico.
7. Radar: copie `RadarAtivos-vX.Y.ex5` para `MQL5/Experts/`, abra um gráfico só para ele e arraste o **RadarAtivos**.

Teste primeiro em **conta demo**.

## Template do gráfico (`templates/basic.tpl`)

Gráfico pronto: fundo preto, candles verde e vermelho, três médias adaptativas (AMA 9, 21 e 200) e a boleta já anexada.

1. Copie `templates/basic.tpl` para `MQL5/Profiles/Templates/`, dentro da pasta de dados do MT5.
2. No gráfico, clique com o botão direito e vá em **Templates → basic**.
3. Para que todo gráfico novo já abra assim, salve também com o nome **default** (**Charts → Template → Save Template**).

O template chama `Experts\Boleta\BoletaChartTrading.ex5`. Coloque o `.ex5` nessa pasta, ou aplique o template e arraste a boleta de novo.

## Compilação

### Windows

Abra `BoletaChartTrading.mq5`, `RelatorioPerformance.mq5` e `RadarAtivos.mq5` no **MetaEditor**, que vem com o MT5, e aperte **F7** em cada um. O `.ex5` é gerado ao lado do `.mq5`.

### Linux (MT5 no Wine)

```bash
./compilar.sh          # compila os três e instala no MT5 local (Experts/Boleta e Indicators/Boleta)
./compilar.sh --dist   # idem + gera dist/<Programa>-v<versão>.ex5
```

Variáveis opcionais:

- `TERMINAL`: pasta do MT5 (padrão `~/.wine/drive_c/Program Files/Tickmill MT5 Terminal`);
- `WINEPREFIX`;
- `WINE`: binário do wine.

O script usa o mesmo Wine do MT5 que estiver aberto, porque versões diferentes do Wine não conseguem conversar entre si (erro *wineserver version mismatch*).

### Distribuir

1. Atualize `#property version` em `BoletaChartTrading.mq5` e/ou `RelatorioPerformance.mq5`.
2. Rode `./compilar.sh --dist`, ou compile com F7 no Windows.
3. Distribua **somente o `.ex5`** que fica em `dist/`. Ele roda em qualquer MT5 sem expor o código-fonte, e funciona em contas e corretoras diferentes.
4. Opcional: publique como *Release* no GitHub, anexando o `.ex5`:
   ```bash
   gh release create v2.41 dist/BoletaChartTrading-v2.41.ex5 dist/RelatorioPerformance-v1.00.ex5 --title "v2.41" --notes "..."
   ```

Os `.ex5` de cada versão ficam versionados em `dist/`. Os demais `.ex5` são ignorados pelo `.gitignore`.

## Limitações conhecidas

- O MT5 só fica conectado a **uma conta por vez**, e um EA não consegue trocar de conta. Para trocar, use **Arquivo → Conectar à conta**.
- As linhas de posição e ordens que o próprio MT5 desenha ficam sempre por cima dos objetos, inclusive do painel.
- No forex, uma ordem limite do lado errado do preço é recusada. A boleta avisa para usar C/V Mercado. Na B3, a ordem limite é enviada normalmente.
- Os custos dependem do que a corretora lança no MT5.
- O relatório mostra só a conta conectada. Para ver outra conta, conecte nela no MT5.
