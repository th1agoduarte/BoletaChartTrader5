# BoletaChartTrader5

Boleta de negociação com *chart trading* para **MetaTrader 5**, escrita em MQL5 (Expert Advisor).

- **Shift + clique** no gráfico compra e **Ctrl + clique** vende. A ordem vira limite ou stop conforme o lado do preço.
- Ao segurar Shift ou Ctrl, aparece uma prévia com as linhas de **entrada, stop e alvo** da estratégia e o **valor em dinheiro** de cada uma, calculado pela quantidade.
- **Ponto de Cobertura**: linha no preço em que o resultado do dia no ativo volta a zero, com o lucro ou prejuízo do dia e a distância até ela.
- **Estratégias** de stop e alvo automáticos, salvas em arquivo.
- **Painel** com conta, status do servidor e do mercado, total financeiro, margem da ordem, resultado e margem da conta.
- **Tela ⚙** para escolher tamanho da fonte, cores, espessuras e estilos das linhas e dos botões.
- Funciona em conta **netting** (B3) e **hedge** (forex/CFD).

## Painel

| Parte | O que faz |
|---|---|
| Topo | Data e hora do servidor, ⚙ (cores, fontes e espessuras) e – / + (minimizar e restaurar). Fica **vermelho** com "ALGO TRADING DESLIGADO" quando o MT5 não permite que o EA opere. |
| Servidor / Mercado | ● Conectado · ping em ms. ● Mercado aberto ou fechado, conforme a sessão de negociação do ativo. |
| Conta + cadeado | Conta conectada (Demo/Real, número, Hedge/Netting). O cadeado **trava** o envio de qualquer ordem. |
| Estrat. | Lista de estratégias (`<Nenhuma>` = sem stop/alvo). O **+** abre o editor (Nome, Stop, Alvo, Salvar, Excluir). |
| Preço | Acompanha o mercado até você mexer no campo. As setinhas andam 1 tick. |
| Qtd / 1 2 3 | Começa no lote mínimo. Os botões 1/2/3 valem 1×, 2× e 3× o lote mínimo (configurável). |
| Total / Margem / Spread | Valor financeiro da ordem (preço × qtd × valor do ponto), margem exigida e custo do spread para essa quantidade. |
| C/V Limite | Ordem limite no preço da boleta. |
| C/V Mercado | Ordem a mercado. |
| Cancel Ord. / Inverter | Cancela as ordens pendentes do ativo / vira a posição. |
| Zerar | Fecha a posição do ativo. |
| Cancelar ordens + Zerar | Faz as duas coisas. |
| Resultado ($ / %) | Qtd, Res. Aberto, Res. do Dia, Médio, Total (bruto, só preço), **Custos** (comissão + taxas + swap do dia, com o detalhe ao passar o mouse), **Líquido** (Total + Custos), Cobertura e a margem da conta (usada, livre, nível). O % é sobre o saldo. |

## Ponto de Cobertura

É o preço em que o resultado do dia no ativo, somando o realizado e o aberto, volta a zero:

```
Realizado_dia + Σ sinal·lotes·(P − preço_entrada) · valor_ponto = 0

P = (Σ sinal·lotes·preço_entrada − Realizado_dia / valor_ponto) / Σ sinal·lotes
```

O sinal é +1 para comprado e −1 para vendido. O valor do ponto vem do próprio ativo, já na moeda da conta.

Por padrão, a Cobertura não considera os custos. Com o parâmetro *incluir custos na Cobertura* ligado, `Realizado_dia` passa a incluir comissão, taxas e swap: a linha marca o empate **líquido**, e o rótulo mostra o resultado líquido.

> Os custos são os que a corretora lança no MT5 (comissão, taxa e swap de cada negócio). Se a corretora não lança corretagem ou emolumentos no MT5, eles não aparecem.

Exemplo no WIN (R$ 0,20 por ponto por contrato): você vende 2 a 120.000 e recompra 1 a 119.800, realizando R$ 40. Fica vendido em 1 a 120.000, e a Cobertura fica em **120.200**.

## Estratégias

Cada estratégia tem **Stop** e **Alvo**. A unidade é definida no parâmetro *Unidade do stop/alvo*:

- *Pontos de preço*: use para WIN e WDO;
- *Ticks*;
- *Points* do MT5: use no forex.

Com uma estratégia selecionada, o stop e o alvo entram sozinhos:

- **netting:** ao abrir, aumentar ou virar a posição, calculados sobre o preço médio;
- **hedge:** uma vez em cada posição nova que ainda não tenha stop e alvo.

Elas ficam salvas em `MQL5/Files/BoletaEstrategias.txt`.

## Cores, fontes e espessuras (⚙)

**Fontes:**

- **Fonte do painel** (7 a 16, padrão 9): aumenta ou diminui a boleta inteira. Botões, campos e espaçamentos crescem junto.
- **Fonte do gráfico** (6 a 16, padrão 8): tamanho dos textos no gráfico (Cobertura e prévia de entrada, stop e alvo).

**Linhas e botões.** Itens configuráveis: Cobertura, prévia de entrada de compra e de venda, prévia de stop, prévia de alvo, botões de compra e de venda, e as linhas de stop/alvo desenhadas pelo próprio MT5.

- Clique na **cor** para abrir a paleta.
- Use **– / +** para a espessura (1 a 5).
- Clique no **estilo** para alternar entre sólida, tracejada, pontilhada e as demais.

As mudanças são salvas na hora em `MQL5/Files/BoletaConfig.txt`. O botão **Padrão** restaura os valores originais.

> O MT5 só desenha espessura maior que 1 em linha **sólida**.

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
| Ponto de Cobertura | Mostrar linha / incluir custos (comissão, taxas, swap) na Cobertura | sim / não |
| | Cor e estilo padrão da linha | dourado / tracejada |
| Painel | Posição X/Y do painel (px) | 10 / 30 |

## Instalação (usuário final)

1. No MT5, abra **Arquivo → Abrir pasta de dados** (*File → Open Data Folder*).
2. Copie `BoletaChartTrading-vX.Y.ex5` para `MQL5/Experts/`.
3. No **Navegador**, clique com o botão direito em *Expert Advisors* e depois em **Atualizar**. Arraste a boleta para o gráfico.
4. Na aba **Comum**, marque **Permitir Algo Trading**. Ligue o botão **Algo Trading** na barra de ferramentas (Ctrl+E): o ícone tem que ficar verde.

Teste primeiro em **conta demo**.

## Template do gráfico (`templates/basic.tpl`)

Gráfico pronto: fundo preto, candles verde e vermelho, três médias adaptativas (AMA 9, 21 e 200) e a boleta já anexada.

1. Copie `templates/basic.tpl` para `MQL5/Profiles/Templates/`, dentro da pasta de dados do MT5.
2. No gráfico, clique com o botão direito e vá em **Templates → basic**.
3. Para que todo gráfico novo já abra assim, salve também com o nome **default** (**Charts → Template → Save Template**).

O template chama `Experts\Boleta\BoletaChartTrading.ex5`. Coloque o `.ex5` nessa pasta, ou aplique o template e arraste a boleta de novo.

## Compilação

### Windows

Abra `BoletaChartTrading.mq5` no **MetaEditor**, que vem com o MT5, e aperte **F7**. O `.ex5` é gerado ao lado do `.mq5`.

### Linux (MT5 no Wine)

```bash
./compilar.sh          # compila e instala no MT5 local, para testar
./compilar.sh --dist   # idem + gera dist/BoletaChartTrading-v<versão>.ex5
```

Variáveis opcionais:

- `TERMINAL`: pasta do MT5 (padrão `~/.wine/drive_c/Program Files/Tickmill MT5 Terminal`);
- `WINEPREFIX`;
- `WINE`: binário do wine.

O script usa o mesmo Wine do MT5 que estiver aberto, porque versões diferentes do Wine não conseguem conversar entre si.

### Distribuir

1. Atualize `#property version` em `BoletaChartTrading.mq5`.
2. Rode `./compilar.sh --dist`, ou compile com F7 no Windows.
3. Distribua **somente o `.ex5`** que fica em `dist/`. Ele roda em qualquer MT5 sem expor o código-fonte, e funciona em contas e corretoras diferentes.
4. Opcional: publique como *Release* no GitHub, anexando o `.ex5`:
   ```bash
   gh release create v2.10 dist/BoletaChartTrading-v2.10.ex5 --title "v2.10" --notes "..."
   ```

O `.ex5` não vai para o git (está no `.gitignore`). Gere de novo a cada versão.

## Limitações conhecidas

- O MT5 só fica conectado a **uma conta por vez**, e um EA não consegue trocar de conta. Para trocar, use **Arquivo → Conectar à conta**.
- As linhas de posição e ordens que o próprio MT5 desenha ficam sempre por cima dos objetos, inclusive do painel.
- No forex, uma ordem limite do lado errado do preço é recusada. A boleta avisa para usar C/V Mercado. Na B3, a ordem limite é enviada normalmente.
