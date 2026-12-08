//+------------------------------------------------------------------+
//|                                          BoletaChartTrading.mq5  |
//|  Boleta com chart trading para MetaTrader 5                      |
//|  - Shift + clique no gráfico: compra (limite ou stop)            |
//|  - Ctrl  + clique no gráfico: venda  (limite ou stop)            |
//|  - C/V Limite, C/V Mercado, Cancelar, Inverter, Zerar            |
//|  - Estratégias (stop/alvo automáticos) salvas em arquivo         |
//|  - Resultado, margem e Ponto de Cobertura do dia                 |
//+------------------------------------------------------------------+
#property copyright   "Uso pessoal"
#property version     "2.43"
#property description "Boleta com chart trading: Shift+clique compra, Ctrl+clique vende."
#property description "Estratégias de stop/alvo, resultado, margem e Ponto de Cobertura do dia."

#include <Trade\Trade.mqh>

enum ENUM_UNIDADE
  {
   UNIDADE_PRECO = 0, // Pontos de preço (WIN/WDO: 1 ponto = 1,0 no preço)
   UNIDADE_TICK  = 1, // Ticks (menor variação do ativo)
   UNIDADE_POINT = 2  // Points do MT5 (_Point)
  };

enum ENUM_COBERTURA
  {
   COB_DIA       = 0, // Do dia (realizado desde a meia-noite)
   COB_ACUMULADA = 1  // Acumulada (realizado desde a data escolhida)
  };

input group "Ordens"
input double          InpQtdPadrao      = 0;          // Quantidade inicial (0 = lote mínimo do ativo)
input double          InpQtd1           = 0;          // Botão 1 (0 = 1x lote mínimo)
input double          InpQtd2           = 0;          // Botão 2 (0 = 2x lote mínimo)
input double          InpQtd3           = 0;          // Botão 3 (0 = 3x lote mínimo)
input double          InpMaxLotes       = 5;          // Máximo de lotes (por ordem e na posição)
input ulong           InpMagic          = 20261206;   // Número mágico
input int             InpDesvio         = 10;         // Desvio máximo a mercado (points)
input bool            InpStopLimit      = false;      // Enviar ordens stop como stop-limite
input int             InpStopLimitTicks = 2;          // Folga do stop-limite (ticks)

input group "Estratégias (stop/alvo)"
input ENUM_UNIDADE    InpUnidade        = UNIDADE_POINT; // Unidade do stop/alvo (WIN/WDO: use Pontos de preço)
input double          InpStopPadrao     = 150;        // Stop da estratégia "Padrão" (criada na 1ª vez)
input double          InpAlvoPadrao     = 300;        // Alvo da estratégia "Padrão"

input group "Chart trading"
input bool            InpAtalhosAtivos  = true;       // Shift/Ctrl + clique ligado

input group "Ponto de Cobertura"
input bool            InpMostrarPC      = true;       // Mostrar linha no gráfico
input ENUM_COBERTURA  InpCobModo        = COB_ACUMULADA; // Cobertura: do dia ou acumulada
input datetime        InpCobDesde       = 0;          // Acumulada: somar o realizado a partir de (1970 = todo o histórico)
input bool            InpIncluirTaxas   = false;      // Incluir custos (comissão, taxas, swap) na Cobertura
input color           InpCorPC          = clrGold;    // Cor padrão da linha (ajuste fino na tela ⚙)
input ENUM_LINE_STYLE InpEstiloPC       = STYLE_DASH; // Estilo padrão da linha

input group "Painel"
input int             InpPainelX        = 10;         // Distância da esquerda (px)
input int             InpPainelY        = 30;         // Distância do topo (px)

//--- layout
#define PFX     "BLT_"
#define PW      200
#define MG      6
#define IW      (PW - 2 * MG)
#define LBLW    48
#define ED_W    176
#define ARQ_EST "BoletaEstrategias.txt"

#define FONTE   "Segoe UI"
#define FONTEB  "Segoe UI Semibold"

//--- cores
const color CFundo     = C'20,20,20';
const color CTopo      = C'34,34,34';
const color CCampo     = C'42,42,42';
const color CBorda     = C'72,72,72';
const color CTexto     = C'220,220,220';
const color CFraco     = C'150,150,150';
const color CCompra    = C'236,160,30';
const color CVenda     = C'28,150,84';
const color CCinza     = C'205,205,205';
const color CCinzaTxt  = C'25,25,25';
const color CZerar     = C'205,40,40';
const color CSel       = C'70,70,70';
const color CPositivo  = C'40,180,95';
const color CNegativo  = C'235,75,75';

//--- estado
CTrade   trade;
double   g_qtd, g_preco;
bool     g_precoManual = false;
bool     g_travado = false, g_modoPct = false;
bool     g_min = false;      // painel minimizado

//--- configuração de cores/espessuras (tela ⚙)
#define NCFG          8
#define CFG_PC        0
#define CFG_ENT_C     1
#define CFG_ENT_V     2
#define CFG_STOP      3
#define CFG_ALVO      4
#define CFG_BTN_C     5
#define CFG_BTN_V     6
#define CFG_MT5_SLTP  7
#define CFG_W         236
#define ARQ_CFG       "BoletaConfig.txt"
string   g_cfgNome[NCFG]    = {"Cobertura", "Entrada compra", "Entrada venda", "Stop (prévia)",
                               "Alvo (prévia)", "Botões compra", "Botões venda", "Stop/alvo do MT5"};
bool     g_cfgEhLinha[NCFG] = {true, true, true, true, true, false, false, false};
color    g_cfgCor[NCFG];
int      g_cfgEsp[NCFG];
int      g_cfgEst[NCFG];
bool     g_cfgAberto = false;
int      g_fontePainel  = 9;     // 9 = tamanho original; o painel inteiro escala junto
int      g_fonteGrafico = 8;     // textos desenhados no gráfico
double   g_esc = 1.0;            // escala do painel = g_fontePainel / 9
int      g_yTrava = 0;           // y lógico do cadeado
int      g_cfgPal = -1;      // item com a paleta aberta
int      g_cfgH = 0;
color    g_paleta[] = {clrGold, clrYellow, C'236,160,30', clrOrangeRed, clrRed, C'235,75,75', clrCrimson, clrMagenta, clrViolet, clrWhite,
                       C'40,180,95', clrLimeGreen, C'28,150,84', clrSeaGreen, clrAqua, clrDeepSkyBlue, C'33,111,219', clrBlue, clrSilver, clrGray};
bool     g_esqAnterior = false, g_previewVisivel = false;
long     g_mouseMoveAnterior = 0;
int      g_ph = 0, g_yEst = 0, g_listaH = 0, g_edH = 0;
bool     g_listaAberta = false, g_editorAberto = false;
double   g_realizado = 0;      // resultado bruto realizado hoje (só preço)
double   g_custoCom   = 0;      // comissões de hoje no ativo
double   g_custoTaxa  = 0;      // taxas (fee) de hoje no ativo
double   g_custoSwap  = 0;      // swap realizado hoje no ativo
double   g_realAcum   = 0;      // Cobertura acumulada: resultado bruto realizado desde o início escolhido
double   g_custoAcum  = 0;      // Cobertura acumulada: custos (comissão + taxas + swap) desde o início escolhido
bool     g_recalcular = true;
datetime g_dia = 0;
//--- estratégias
string   g_eNome[];
double   g_eStop[], g_eAlvo[];
int      g_eSel = -1;
//--- controle do OCO
ulong    g_ocoTicket = 0;
long     g_ocoTipo   = -1;
double   g_ocoVol    = 0;
ulong    g_processados[];

//+------------------------------------------------------------------+
//| Utilidades de ativo e formatação                                 |
//+------------------------------------------------------------------+
double TickSize()
  {
   double t = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   return (t > 0) ? t : _Point;
  }

double NormalizaPreco(double p)
  {
   double t = TickSize();
   return NormalizeDouble(MathRound(p / t) * t, _Digits);
  }

int VolDigits()
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st <= 0) return 0;
   int d = 0;
   while(d < 8 && MathAbs(st * MathPow(10, d) - MathRound(st * MathPow(10, d))) > 1e-8) d++;
   return d;
  }

double VolMin()
  {
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   return (mn > 0) ? mn : 1;
  }

double NormalizaVol(double v)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(st <= 0) st = 1;
   v = MathRound(v / st) * st;
   if(v < VolMin()) v = VolMin();
   if(mx > 0 && v > mx) v = mx;
   return NormalizeDouble(v, VolDigits());
  }

double Distancia(double v)
  {
   switch(InpUnidade)
     {
      case UNIDADE_TICK:  return v * TickSize();
      case UNIDADE_POINT: return v * _Point;
      default:            return v;
     }
  }

string NomeUnidade()
  {
   switch(InpUnidade)
     {
      case UNIDADE_TICK:  return "ticks";
      case UNIDADE_POINT: return "points";
      default:            return "pontos";
     }
  }

bool ContaHedge()
  {
   return (ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING;
  }

double PrecoAtual()
  {
   double p = SymbolInfoDouble(_Symbol, SYMBOL_LAST);
   if(p <= 0) p = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return p;
  }

//--- valor financeiro de 1,0 de preço para 1 lote, na moeda da conta
double ValorPorUnidade()
  {
   double tick = TickSize();
   double p = PrecoAtual();
   if(p > 0)
     {
      double dist = tick * 100, lucro = 0;
      if(OrderCalcProfit(ORDER_TYPE_BUY, _Symbol, 1.0, p, p + dist, lucro) && lucro > 0)
         return lucro / dist;
     }
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   return (tv > 0) ? tv / tick : 0;
  }

//--- número no formato brasileiro: 341.930,00
string FormataBR(double v, int dig)
  {
   string s = DoubleToString(MathAbs(v), dig);
   string inteiro = s, dec = "";
   int ponto = StringFind(s, ".");
   if(ponto >= 0) { inteiro = StringSubstr(s, 0, ponto); dec = StringSubstr(s, ponto + 1); }
   string r = "";
   int n = StringLen(inteiro);
   for(int i = 0; i < n; i++)
     {
      if(i > 0 && (n - i) % 3 == 0) r += ".";
      r += StringSubstr(inteiro, i, 1);
     }
   if(dec != "") r += "," + dec;
   bool zero = (StringToDouble(s) == 0);
   return (v < 0 && !zero) ? "-" + r : r;
  }

string SimboloMoeda()
  {
   string m = AccountInfoString(ACCOUNT_CURRENCY);
   if(m == "BRL") return "R$";
   if(m == "USD") return "US$";
   if(m == "EUR") return "€";
   return m;
  }

string Dinheiro(double v) { return SimboloMoeda() + " " + FormataBR(v, 2); }

string ValorRes(double v)
  {
   if(!g_modoPct) return Dinheiro(v);
   double saldo = AccountInfoDouble(ACCOUNT_BALANCE);
   return (saldo > 0) ? FormataBR(v / saldo * 100.0, 2) + " %" : "-";
  }

color CorSinal(double v)
  {
   if(v > 0.004)  return CPositivo;
   if(v < -0.004) return CNegativo;
   return CTexto;
  }

string NomeTipo(ENUM_ORDER_TYPE t)
  {
   switch(t)
     {
      case ORDER_TYPE_BUY_LIMIT:       return "COMPRA LIMITE";
      case ORDER_TYPE_BUY_STOP:        return "COMPRA STOP";
      case ORDER_TYPE_BUY_STOP_LIMIT:  return "COMPRA STOP-LIM";
      case ORDER_TYPE_SELL_LIMIT:      return "VENDA LIMITE";
      case ORDER_TYPE_SELL_STOP:       return "VENDA STOP";
      case ORDER_TYPE_SELL_STOP_LIMIT: return "VENDA STOP-LIM";
      case ORDER_TYPE_BUY:             return "COMPRA";
      case ORDER_TYPE_SELL:            return "VENDA";
      default:                         return EnumToString(t);
     }
  }

double LeNumeroTexto(string s, double atual)
  {
   StringReplace(s, ",", ".");
   StringTrimLeft(s); StringTrimRight(s);
   if(s == "") return atual;
   double v = StringToDouble(s);
   return (v >= 0) ? v : atual;
  }

double LeNumero(string id, double atual)
  {
   return LeNumeroTexto(ObjectGetString(0, PFX + id, OBJPROP_TEXT), atual);
  }

//+------------------------------------------------------------------+
//| Objetos gráficos                                                 |
//+------------------------------------------------------------------+
void Obj(const string n, ENUM_OBJECT tipo)
  {
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, tipo, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, n, OBJPROP_BACK, false);
  }

//--- escala do painel: coordenadas lógicas -> pixels
int PX(int x)   { return InpPainelX + (int)MathRound((x - InpPainelX) * g_esc); }
int PY(int y)   { return InpPainelY + (int)MathRound((y - InpPainelY) * g_esc); }
int ZZ(int v)   { return (int)MathRound(v * g_esc); }
int FT(int tam) { return (int)MathMax(5, MathRound(tam * g_esc)); }

void Pos(const string n, int x, int y)
  {
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, PX(x));
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, PY(y));
  }

//--- rótulo em pixels absolutos do gráfico (prévia), sem escala do painel
void TxtAbs(string id, int x, int y, string texto, color cor, int tam, string fonte, int z)
  {
   string n = PFX + id;
   Obj(n, OBJ_LABEL);
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, tam);
   ObjectSetString(0, n, OBJPROP_FONT, fonte);
   ObjectSetString(0, n, OBJPROP_TEXT, texto);
   ObjectSetInteger(0, n, OBJPROP_ZORDER, z);
  }

void Ret(string id, int x, int y, int w, int h, color bg, color borda, int z = 10)
  {
   string n = PFX + id;
   Obj(n, OBJ_RECTANGLE_LABEL);
   Pos(n, x, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, ZZ(w));
   ObjectSetInteger(0, n, OBJPROP_YSIZE, ZZ(h));
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, n, OBJPROP_COLOR, borda);
   ObjectSetInteger(0, n, OBJPROP_ZORDER, z);
  }

void Txt(string id, int x, int y, string texto, color cor, int tam = 9,
         ENUM_ANCHOR_POINT anc = ANCHOR_LEFT_UPPER, string fonte = FONTE, int z = 11)
  {
   string n = PFX + id;
   Obj(n, OBJ_LABEL);
   Pos(n, x, y);
   ObjectSetInteger(0, n, OBJPROP_ANCHOR, anc);
   ObjectSetInteger(0, n, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, FT(tam));
   ObjectSetString(0, n, OBJPROP_FONT, fonte);
   ObjectSetString(0, n, OBJPROP_TEXT, texto);
   ObjectSetInteger(0, n, OBJPROP_ZORDER, z);
  }

void SetTxt(string id, string texto, color cor = clrNONE)
  {
   string n = PFX + id;
   if(ObjectFind(0, n) < 0) return;
   if(ObjectGetString(0, n, OBJPROP_TEXT) != texto) ObjectSetString(0, n, OBJPROP_TEXT, texto);
   if(cor != clrNONE) ObjectSetInteger(0, n, OBJPROP_COLOR, cor);
  }

void Btn(string id, int x, int y, int w, int h, string texto, color bg, color cor = clrWhite,
         int tam = 9, string fonte = FONTEB, int z = 12)
  {
   string n = PFX + id;
   Obj(n, OBJ_BUTTON);
   Pos(n, x, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, ZZ(w));
   ObjectSetInteger(0, n, OBJPROP_YSIZE, ZZ(h));
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_BORDER_COLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_COLOR, cor);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, FT(tam));
   ObjectSetString(0, n, OBJPROP_FONT, fonte);
   ObjectSetString(0, n, OBJPROP_TEXT, texto);
   ObjectSetInteger(0, n, OBJPROP_STATE, false);
   ObjectSetInteger(0, n, OBJPROP_ZORDER, z);
  }

void SetBtn(string id, string texto, color bg, color cor = clrNONE)
  {
   string n = PFX + id;
   if(ObjectFind(0, n) < 0) return;
   ObjectSetString(0, n, OBJPROP_TEXT, texto);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_BORDER_COLOR, bg);
   if(cor != clrNONE) ObjectSetInteger(0, n, OBJPROP_COLOR, cor);
  }

void Edt(string id, int x, int y, int w, int h, string texto, ENUM_ALIGN_MODE alinha = ALIGN_LEFT,
         bool somenteLeitura = false, int z = 12)
  {
   string n = PFX + id;
   Obj(n, OBJ_EDIT);
   Pos(n, x, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, ZZ(w));
   ObjectSetInteger(0, n, OBJPROP_YSIZE, ZZ(h));
   ObjectSetInteger(0, n, OBJPROP_ALIGN, alinha);
   ObjectSetInteger(0, n, OBJPROP_READONLY, somenteLeitura);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, CCampo);
   ObjectSetInteger(0, n, OBJPROP_BORDER_COLOR, CBorda);
   ObjectSetInteger(0, n, OBJPROP_COLOR, CTexto);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, FT(9));
   ObjectSetString(0, n, OBJPROP_FONT, FONTE);
   ObjectSetString(0, n, OBJPROP_TEXT, texto);
   ObjectSetInteger(0, n, OBJPROP_ZORDER, z);
  }

void Dica(string id, string texto)
  {
   if(ObjectFind(0, PFX + id) >= 0) ObjectSetString(0, PFX + id, OBJPROP_TOOLTIP, texto);
  }

//--- campo numérico com setinhas (Wingdings 3: p = ▲, q = ▼)
void CampoSeta(string id, int x, int y, int w, string texto)
  {
   Edt(id, x, y, w - 16, 22, texto);
   Btn(id + "up", x + w - 16, y,      16, 11, "p", CCampo, CTexto, 6, "Wingdings 3");
   Btn(id + "dn", x + w - 16, y + 11, 16, 11, "q", CCampo, CTexto, 6, "Wingdings 3");
  }

//+------------------------------------------------------------------+
//| Painel                                                           |
//+------------------------------------------------------------------+
void CriaPainel()
  {
   int x = InpPainelX, y = InpPainelY;
   int cx = x + MG, dir = x + PW - MG;
   int cw = IW - LBLW;                    // largura do campo após o rótulo
   int half = (IW - 4) / 2;               // 92
   int yy = y;

   Ret("fundo", x, y, PW, 10, CFundo, CBorda);
   Ret("topo",  x, y, PW, 24, CTopo, CBorda);
   Txt("hora", x + (PW - 46) / 2, yy + 4, "", CTexto, 10, ANCHOR_UPPER, FONTEB);
   Btn("cfgbtn", x + PW - 45, yy + 2, 20, 20, "@", CTopo, CTexto, 11, "Webdings", 13);   // Webdings @ = engrenagem
   Dica("cfgbtn", "Cores, fontes e espessuras");
   Btn("minbtn", x + PW - 23, yy + 2, 20, 20, g_min ? "+" : "–", CTopo, CTexto, 11, FONTEB, 13);
   Dica("minbtn", g_min ? "Restaurar boleta" : "Minimizar boleta");
   if(g_min)
     {
      g_ph = 24;
      ObjectSetInteger(0, PFX + "fundo", OBJPROP_YSIZE, ZZ(g_ph));
      return;
     }
   yy += 24 + 4;

   //--- status do servidor (Wingdings l = ●)
   Txt("srvdot", cx, yy + 2, "l", CFraco, 7, ANCHOR_LEFT_UPPER, "Wingdings");
   Txt("srv", cx + 12, yy, "", CTexto, 8);
   yy += 15;
   //--- status do mercado na linha de baixo
   Txt("mktdot", cx, yy + 2, "l", CFraco, 7, ANCHOR_LEFT_UPPER, "Wingdings");
   Txt("mkt", cx + 12, yy, "", CFraco, 8);
   yy += 15 + 4;

   //--- conta + cadeado
   Edt("conta", cx, yy, IW - 26, 22, "", ALIGN_LEFT, true);
   CriaCadeado(cx + IW - 22, yy);
   yy += 26 + 4;

   //--- estratégia
   g_yEst = yy;
   Txt("lest", cx, yy + 4, "Estrat.", CTexto);
   Edt("estrat", cx + LBLW, yy, cw - 26, 22, "", ALIGN_LEFT, true);
   Txt("estratseta", cx + LBLW + cw - 26 - 5, yy + 6, "q", CTexto, 7, ANCHOR_RIGHT_UPPER, "Wingdings 3", 13);
   Btn("estmais", cx + IW - 22, yy, 22, 22, "+", CCampo, CTexto, 11);
   Dica("estmais", "Criar / editar estratégia");
   yy += 26;

   //--- preço e quantidade
   Txt("lpreco", cx, yy + 4, "Preço", CTexto);
   CampoSeta("preco", cx + LBLW, yy, cw, "");
   yy += 26;
   Txt("lqtd", cx, yy + 4, "Qtd", CTexto);
   CampoSeta("qtd", cx + LBLW, yy, cw, DoubleToString(g_qtd, VolDigits()));
   yy += 26;

   //--- atalhos de quantidade
   int w3 = (IW - 8) / 3;
   Btn("q1", cx,              yy, w3, 20, FormataBR(QtdBotao(1), VolDigits()), CCinza, CCinzaTxt, 9);
   Btn("q2", cx + w3 + 4,     yy, w3, 20, FormataBR(QtdBotao(2), VolDigits()), CCinza, CCinzaTxt, 9);
   Btn("q3", cx + 2 * w3 + 8, yy, w3, 20, FormataBR(QtdBotao(3), VolDigits()), CCinza, CCinzaTxt, 9);
   yy += 24 + 4;

   //--- total e margem da ordem
   Txt("ltotal", cx, yy + 4, "Total", CTexto);
   Edt("total", cx + LBLW, yy, cw - 30, 22, "", ALIGN_RIGHT, true);
   Txt("mtotal", dir, yy + 5, SimboloMoeda(), CFraco, 8, ANCHOR_RIGHT_UPPER);
   yy += 26;
   Txt("lmargem", cx, yy + 4, "Margem", CTexto);
   Edt("margem", cx + LBLW, yy, cw - 30, 22, "", ALIGN_RIGHT, true);
   Txt("mmargem", dir, yy + 5, SimboloMoeda(), CFraco, 8, ANCHOR_RIGHT_UPPER);
   Dica("margem", "Margem exigida para esta quantidade");
   yy += 26;
   Txt("lspread", cx, yy + 4, "Spread", CTexto);
   Edt("spread", cx + LBLW, yy, cw - 30, 22, "", ALIGN_RIGHT, true);
   Txt("mspread", dir, yy + 5, SimboloMoeda(), CFraco, 8, ANCHOR_RIGHT_UPPER);
   yy += 26 + 4;

   //--- botões de ordem
   Btn("climite",  cx,            yy, half, 24, "C Limite",  g_cfgCor[CFG_BTN_C], clrWhite);
   Btn("vlimite",  cx + half + 4, yy, half, 24, "V Limite",  g_cfgCor[CFG_BTN_V], clrWhite);
   yy += 28;
   Btn("cmercado", cx,            yy, half, 24, "C Mercado", g_cfgCor[CFG_BTN_C], clrWhite);
   Btn("vmercado", cx + half + 4, yy, half, 24, "V Mercado", g_cfgCor[CFG_BTN_V], clrWhite);
   yy += 28;
   Btn("cancelar", cx,            yy, half, 24, "Cancel Ord.", CCinza, CCinzaTxt);
   Btn("inverter", cx + half + 4, yy, half, 24, "Inverter",    CCinza, CCinzaTxt);
   yy += 28;
   Btn("zerar",    cx, yy, IW, 24, "Zerar", CZerar, clrWhite);
   yy += 28;
   Btn("cancelzerar", cx, yy, IW, 24, "Cancelar ordens + Zerar", CZerar, clrWhite);
   yy += 28 + 4;

   //--- resultado
   Txt("lres", cx, yy + 3, "Resultado", CTexto, 9, ANCHOR_LEFT_UPPER, FONTEB);
   Btn("modo_d", cx + IW - 46, yy, 22, 20, "$", CCampo, CTexto, 9);
   Btn("modo_p", cx + IW - 22, yy, 22, 20, "%", CCampo, CTexto, 9);
   yy += 24 + 2;

   string rot[] = {"Qtd", "Res. Aberto", "Res. do Dia", "Médio", "Total", "Custos", "Líquido", "Cobertura",
                   "Margem usada", "Margem livre", "Nível margem"};
   string ids[] = {"rq", "rab", "rdia", "rmed", "rtot", "rcus", "rliq", "rpc", "rmu", "rml", "rnm"};
   int ypc = yy;
   for(int i = 0; i < ArraySize(ids); i++)
     {
      if(ids[i] == "rpc") ypc = yy;
      if(ids[i] == "rmu")
        {
         Ret("sep1", cx, yy + 2, IW, 1, CBorda, CBorda);
         yy += 6;
        }
      Txt("l" + ids[i], cx,  yy, rot[i], CTexto, 9);
      Txt("v" + ids[i], dir, yy, "-",    CTexto, 9, ANCHOR_RIGHT_UPPER);
      yy += 18;
     }
   ObjectSetInteger(0, PFX + "lrpc", OBJPROP_COLOR, g_cfgCor[CFG_PC]);
   if(InpCobModo == COB_ACUMULADA)
     {
      Btn("cobini", cx + 66, ypc - 1, 18, 16, "q", CCampo, CTexto, 8, "Webdings");   // Webdings q = setas em círculo
      Dica("cobini", "Recomeçar a Cobertura acumulada a partir de agora");
     }
   yy += 2;

   Ret("sep2", cx, yy, IW, 1, CBorda, CBorda);
   yy += 5;
   Txt("status", cx, yy, "Pronto", CFraco, 8);
   yy += 15;
   Txt("dica", cx, yy, CabeTexto("Shift+clique compra · Ctrl+clique vende", 8, IW - 2), CFraco, 8);
   yy += 15;

   g_ph = yy - y + 3;
   ObjectSetInteger(0, PFX + "fundo", OBJPROP_YSIZE, ZZ(g_ph));
  }

double QtdBotao(int n)
  {
   double v = (n == 1) ? InpQtd1 : (n == 2) ? InpQtd2 : InpQtd3;
   if(v <= 0) v = n * VolMin();
   return NormalizaVol(v);
  }

//--- corta o texto para caber na largura (em pixels) com a fonte do rótulo
string CabeTexto(string s, int tam, int maxw, string fonte = FONTE)
  {
   TextSetFont(fonte, -FT(tam) * 10);
   maxw = ZZ(maxw);
   uint w = 0, h = 0;
   TextGetSize(s, w, h);
   if((int)w <= maxw) return s;
   while(StringLen(s) > 1)
     {
      s = StringSubstr(s, 0, StringLen(s) - 1);
      TextGetSize(s + "…", w, h);
      if((int)w <= maxw) return s + "…";
     }
   return s;
  }

void Status(string msg, bool ok)
  {
   Print(msg);
   SetTxt("status", CabeTexto(msg, 8, IW - 2), ok ? CPositivo : CNegativo);
  }

//--- cadeado desenhado com retângulos: alça + corpo
void CriaCadeado(int x, int y)
  {
   Ret("trava",   x,     y,     22, 22, CCampo, CBorda, 12);
   g_yTrava = y;
   Ret("trava_a", x + 7, y + 4, 8, 9,  CCampo, CFraco, 13);
   Ret("trava_c", x + 5, y + 9, 12, 9, CFraco, CFraco, 14);
  }

void AtualizaCadeado()
  {
   int x = InpPainelX + MG + IW - 22;
   color c = g_travado ? CNegativo : CPositivo;
   //--- destravado: alça levantada para a direita
   ObjectSetInteger(0, PFX + "trava_a", OBJPROP_XDISTANCE, PX(g_travado ? x + 7 : x + 10));
   ObjectSetInteger(0, PFX + "trava_a", OBJPROP_YDISTANCE, PY(g_yTrava + (g_travado ? 4 : 2)));
   ObjectSetInteger(0, PFX + "trava_a", OBJPROP_COLOR, c);
   ObjectSetInteger(0, PFX + "trava_c", OBJPROP_COLOR, c);
   ObjectSetInteger(0, PFX + "trava_c", OBJPROP_BGCOLOR, c);
   string d = g_travado ? "Boleta TRAVADA - clique para liberar" : "Boleta liberada - clique para travar";
   Dica("trava", d); Dica("trava_a", d); Dica("trava_c", d);
  }

//--- conexão, ping e sessão do ativo
bool MercadoAberto()
  {
   if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_DISABLED) return false;
   MqlDateTime t;
   TimeToStruct(TimeTradeServer(), t);
   uint seg = (uint)(t.hour * 3600 + t.min * 60 + t.sec);
   datetime de, ate;
   for(uint i = 0; SymbolInfoSessionTrade(_Symbol, (ENUM_DAY_OF_WEEK)t.day_of_week, i, de, ate); i++)
     {
      uint a = (uint)de, b = (uint)ate;
      if(b == 0 || b > 86400) b = 86400;
      if(seg >= a && seg < b) return true;
     }
   return false;
  }

void AtualizaServidor()
  {
   if(g_min) return;
   bool con = TerminalInfoInteger(TERMINAL_CONNECTED);
   ObjectSetInteger(0, PFX + "srvdot", OBJPROP_COLOR, con ? CPositivo : CNegativo);
   string s = "Desconectado";
   if(con)
     {
      long ping = TerminalInfoInteger(TERMINAL_PING_LAST) / 1000;
      s = "Conectado · " + (string)ping + " ms";
     }
   SetTxt("srv", s, con ? CTexto : CNegativo);
   Dica("srv", AccountInfoString(ACCOUNT_SERVER));
   bool aberto = MercadoAberto();
   ObjectSetInteger(0, PFX + "mktdot", OBJPROP_COLOR, aberto ? CPositivo : CNegativo);
   SetTxt("mkt", aberto ? "Mercado aberto" : "Mercado fechado", aberto ? CTexto : CNegativo);
  }

string DataHora()
  {
   MqlDateTime t;
   TimeToStruct(TimeTradeServer(), t);
   return StringFormat("%02d/%02d/%04d %02d:%02d", t.day, t.mon, t.year, t.hour, t.min);
  }

string TextoConta()
  {
   long modo = AccountInfoInteger(ACCOUNT_TRADE_MODE);
   string tipo = (modo == ACCOUNT_TRADE_MODE_DEMO) ? "Demo" : (modo == ACCOUNT_TRADE_MODE_CONTEST) ? "Torneio" : "Real";
   return tipo + " " + (string)AccountInfoInteger(ACCOUNT_LOGIN) + " · " + (ContaHedge() ? "Hedge" : "Netting");
  }

void AtualizaCabecalho()
  {
   bool ok = TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) && MQLInfoInteger(MQL_TRADE_ALLOWED);
   ObjectSetInteger(0, PFX + "topo", OBJPROP_BGCOLOR, ok ? CTopo : CZerar);
   string bts[] = {"minbtn", "cfgbtn"};
   for(int i = 0; i < ArraySize(bts); i++)
     {
      ObjectSetInteger(0, PFX + bts[i], OBJPROP_BGCOLOR, ok ? CTopo : CZerar);
      ObjectSetInteger(0, PFX + bts[i], OBJPROP_BORDER_COLOR, ok ? CTopo : CZerar);
     }
   ObjectSetInteger(0, PFX + "hora", OBJPROP_FONTSIZE, FT(ok ? 10 : 9));
   SetTxt("hora", CabeTexto(ok ? DataHora() : "ALGO TRADING DESLIGADO", ok ? 10 : 9, PW - 52, FONTEB), ok ? CTexto : clrWhite);
  }

void AtualizaConta()
  {
   SetTxt("conta", TextoConta());
   Dica("conta", AccountInfoString(ACCOUNT_SERVER) + " - " + AccountInfoString(ACCOUNT_COMPANY) +
        "\nPara trocar de conta: Arquivo > Conectar à conta");
   AtualizaCadeado();
  }

void AtualizaModo()
  {
   SetBtn("modo_d", "$", g_modoPct ? CCampo : CSel, g_modoPct ? CFraco : clrWhite);
   SetBtn("modo_p", "%", g_modoPct ? CSel : CCampo, g_modoPct ? clrWhite : CFraco);
  }

void EscreveQtd()   { SetTxt("qtd", DoubleToString(g_qtd, VolDigits())); }
void EscrevePreco() { SetTxt("preco", DoubleToString(g_preco, _Digits)); }

bool DentroRet(int x, int y, int rx, int ry, int rw, int rh)
  {
   return x >= rx && x <= rx + rw && y >= ry && y <= ry + rh;
  }

//--- janela do indicador RelatorioPerformance no mesmo gráfico: cliques ali não viram ordem
bool DentroRelatorio(int x, int y)
  {
   string r = "BLR_canvas";
   if(ObjectFind(0, r) < 0) return false;
   int rx = (int)ObjectGetInteger(0, r, OBJPROP_XDISTANCE), ry = (int)ObjectGetInteger(0, r, OBJPROP_YDISTANCE);
   int rw = (int)ObjectGetInteger(0, r, OBJPROP_XSIZE),     rh = (int)ObjectGetInteger(0, r, OBJPROP_YSIZE);
   return DentroRet(x, y, rx, ry, rw, rh);
  }

bool DentroDoPainel(int x, int y)
  {
   if(DentroRelatorio(x, y)) return true;
   x = InpPainelX + (int)MathRound((x - InpPainelX) / g_esc);
   y = InpPainelY + (int)MathRound((y - InpPainelY) / g_esc);
   if(DentroRet(x, y, InpPainelX, InpPainelY, PW, g_ph)) return true;
   if(g_listaAberta && DentroRet(x, y, InpPainelX + MG + LBLW, g_yEst + 22, IW - LBLW - 26, g_listaH)) return true;
   if(g_editorAberto && DentroRet(x, y, InpPainelX + PW + 4, g_yEst, ED_W, g_edH)) return true;
   if(g_cfgAberto && DentroRet(x, y, InpPainelX + PW + 4, InpPainelY, CFG_W, g_cfgH)) return true;
   return false;
  }

string GvMin() { return PFX + "min_" + (string)ChartID(); }

//--- (re)cria o painel inteiro no modo atual e repõe o estado dos campos
void MontaPainel()
  {
   g_esc = g_fontePainel / 9.0;
   bool cfg = g_cfgAberto;
   FechaLista();
   FechaEditor();
   EscondePreview();
   ObjectsDeleteAll(0, PFX);
   CriaPainel();
   if(!g_min)
     {
      AtualizaConta();
      AtualizaEstrat();
      AtualizaModo();
     }
   if(cfg) AbreConfig();
   AtualizaInfo();
   ChartRedraw();
  }

void AlternaMinimizar()
  {
   g_min = !g_min;
   GlobalVariableSet(GvMin(), g_min ? 1 : 0);
   MontaPainel();
  }

//+------------------------------------------------------------------+
//| Tela de configuração: cores, espessuras e estilos                |
//+------------------------------------------------------------------+
void CfgPadrao()
  {
   g_cfgCor[CFG_PC]       = InpCorPC;               g_cfgEst[CFG_PC]    = InpEstiloPC;
   g_cfgCor[CFG_ENT_C]    = C'236,160,30';          g_cfgEst[CFG_ENT_C] = STYLE_DOT;
   g_cfgCor[CFG_ENT_V]    = C'28,190,100';          g_cfgEst[CFG_ENT_V] = STYLE_DOT;
   g_cfgCor[CFG_STOP]     = CNegativo;              g_cfgEst[CFG_STOP]  = STYLE_DASH;
   g_cfgCor[CFG_ALVO]     = CPositivo;              g_cfgEst[CFG_ALVO]  = STYLE_DASH;
   g_cfgCor[CFG_BTN_C]    = CCompra;                g_cfgEst[CFG_BTN_C] = STYLE_SOLID;
   g_cfgCor[CFG_BTN_V]    = CVenda;                 g_cfgEst[CFG_BTN_V] = STYLE_SOLID;
   g_cfgCor[CFG_MT5_SLTP] = clrRed;                 g_cfgEst[CFG_MT5_SLTP] = STYLE_SOLID;
   for(int i = 0; i < NCFG; i++) g_cfgEsp[i] = 1;
   g_fontePainel  = 9;
   g_fonteGrafico = 8;
  }

void SalvaConfig()
  {
   int h = FileOpen(ARQ_CFG, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE) { Print("Erro ao salvar configuração: ", GetLastError()); return; }
   for(int i = 0; i < NCFG; i++)
      FileWriteString(h, (string)i + ";" + (string)(long)g_cfgCor[i] + ";" + (string)g_cfgEsp[i] + ";" + (string)g_cfgEst[i] + "\r\n");
   FileWriteString(h, "fp;" + (string)g_fontePainel + "\r\n");
   FileWriteString(h, "fg;" + (string)g_fonteGrafico + "\r\n");
   FileClose(h);
  }

void CarregaConfig()
  {
   CfgPadrao();
   if(!FileIsExist(ARQ_CFG)) return;
   int h = FileOpen(ARQ_CFG, FILE_READ | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE) return;
   while(!FileIsEnding(h))
     {
      string p[];
      int np = StringSplit(FileReadString(h), ';', p);
      if(np >= 2 && p[0] == "fp") { g_fontePainel  = (int)MathMax(7, MathMin(16, StringToInteger(p[1]))); continue; }
      if(np >= 2 && p[0] == "fg") { g_fonteGrafico = (int)MathMax(6, MathMin(16, StringToInteger(p[1]))); continue; }
      if(np < 4) continue;
      int i = (int)StringToInteger(p[0]);
      if(i < 0 || i >= NCFG) continue;
      g_cfgCor[i] = (color)StringToInteger(p[1]);
      g_cfgEsp[i] = (int)MathMax(1, MathMin(5, StringToInteger(p[2])));
      g_cfgEst[i] = (int)MathMax(0, MathMin(4, StringToInteger(p[3])));
     }
   FileClose(h);
  }

//--- cor das linhas de stop/alvo que o próprio MT5 desenha
void AplicaCorMT5()
  {
   ChartSetInteger(0, CHART_COLOR_STOP_LEVEL, g_cfgCor[CFG_MT5_SLTP]);
  }

string NomeEstilo(int e)
  {
   switch(e)
     {
      case STYLE_SOLID:   return "Sólida";
      case STYLE_DASH:    return "Tracej.";
      case STYLE_DOT:     return "Pontil.";
      case STYLE_DASHDOT: return "Tr-pt";
      default:            return "Tr-pt-pt";
     }
  }

void FechaConfig()
  {
   ObjectsDeleteAll(0, PFX + "S_");
   g_cfgAberto = false;
   g_cfgPal = -1;
  }

void AbreConfig()
  {
   ObjectsDeleteAll(0, PFX + "S_");
   FechaEditor();
   FechaLista();
   int x = InpPainelX + PW + 4, y = InpPainelY, cx = x + MG, w = CFG_W, iw = CFG_W - 2 * MG;
   int yy = y;

   Ret("S_fundo", x, y, w, 10, CFundo, CBorda, 20);
   Ret("S_topo",  x, y, w, 24, CTopo, CBorda, 20);
   Txt("S_tit", x + w / 2, yy + 4, "Cores, fontes e espessuras", CTexto, 10, ANCHOR_UPPER, FONTEB, 21);
   yy += 24 + MG;

   //--- tamanhos de fonte
   Txt("S_lfp", cx, yy + 3, "Fonte do painel", CTexto, 9, ANCHOR_LEFT_UPPER, FONTE, 21);
   Btn("S_fpm", cx + 130, yy + 1, 16, 18, "-", CCampo, CTexto, 9, FONTEB, 22);
   Txt("S_fpv", cx + 153, yy + 3, (string)g_fontePainel, CTexto, 9, ANCHOR_UPPER, FONTE, 21);
   Btn("S_fpp", cx + 160, yy + 1, 16, 18, "+", CCampo, CTexto, 9, FONTEB, 22);
   yy += 22;
   Txt("S_lfg", cx, yy + 3, "Fonte do gráfico", CTexto, 9, ANCHOR_LEFT_UPPER, FONTE, 21);
   Btn("S_fgm", cx + 130, yy + 1, 16, 18, "-", CCampo, CTexto, 9, FONTEB, 22);
   Txt("S_fgv", cx + 153, yy + 3, (string)g_fonteGrafico, CTexto, 9, ANCHOR_UPPER, FONTE, 21);
   Btn("S_fgp", cx + 160, yy + 1, 16, 18, "+", CCampo, CTexto, 9, FONTEB, 22);
   yy += 22;
   Ret("S_sep", cx, yy + 2, iw, 1, CBorda, CBorda, 21);
   yy += 8;
   Txt("S_h1", cx,       yy, "Item",   CFraco, 8, ANCHOR_LEFT_UPPER, FONTE, 21);
   Txt("S_h2", cx + 102, yy, "Cor",    CFraco, 8, ANCHOR_LEFT_UPPER, FONTE, 21);
   Txt("S_h3", cx + 138, yy, "Esp.",   CFraco, 8, ANCHOR_LEFT_UPPER, FONTE, 21);
   Txt("S_h4", cx + 182, yy, "Estilo", CFraco, 8, ANCHOR_LEFT_UPPER, FONTE, 21);
   yy += 16;

   for(int i = 0; i < NCFG; i++)
     {
      string k = (string)i;
      Txt("S_l" + k, cx, yy + 3, g_cfgNome[i], CTexto, 9, ANCHOR_LEFT_UPPER, FONTE, 21);
      Btn("S_cor_" + k, cx + 100, yy + 1, 26, 18, "", g_cfgCor[i], clrWhite, 8, FONTE, 22);
      ObjectSetInteger(0, PFX + "S_cor_" + k, OBJPROP_BORDER_COLOR, (g_cfgPal == i) ? clrWhite : CBorda);
      if(g_cfgEhLinha[i])
        {
         Btn("S_menos_" + k, cx + 130, yy + 1, 16, 18, "-", CCampo, CTexto, 9, FONTEB, 22);
         Txt("S_esp_" + k,   cx + 153, yy + 3, (string)g_cfgEsp[i], CTexto, 9, ANCHOR_UPPER, FONTE, 21);
         Btn("S_mais_" + k,  cx + 160, yy + 1, 16, 18, "+", CCampo, CTexto, 9, FONTEB, 22);
         Btn("S_est_" + k,   cx + 180, yy + 1, iw - 180, 18, NomeEstilo(g_cfgEst[i]), CCampo, CTexto, 8, FONTE, 22);
        }
      yy += 22;
      if(g_cfgPal == i)
        {
         int n = ArraySize(g_paleta);
         for(int j = 0; j < n; j++)
            Btn("S_pal_" + (string)j, cx + (j % 10) * 22, yy + (j / 10) * 18, 20, 16, "", g_paleta[j], clrWhite, 8, FONTE, 23);
         yy += ((n + 9) / 10) * 18 + 4;
        }
     }

   yy += 2;
   Txt("S_nota", cx, yy, CabeTexto("Espessura > 1 só aparece em linha sólida", 8, iw), CFraco, 8, ANCHOR_LEFT_UPPER, FONTE, 21);
   yy += 16;
   int half = (iw - 4) / 2;
   Btn("S_padrao", cx,            yy, half, 22, "Padrão", CCinza, CCinzaTxt, 8, FONTEB, 22);
   Btn("S_fechar", cx + half + 4, yy, half, 22, "Fechar", CCinza, CCinzaTxt, 8, FONTEB, 22);
   yy += 22 + MG;

   g_cfgH = yy - y;
   ObjectSetInteger(0, PFX + "S_fundo", OBJPROP_YSIZE, ZZ(g_cfgH));
   g_cfgAberto = true;
  }

//--- grava, aplica e redesenha tudo com a configuração nova
void AplicaConfig()
  {
   SalvaConfig();
   AplicaCorMT5();
   g_cfgAberto = true;
   MontaPainel();
  }

int IndiceDe(string b, string prefixo) { return (int)StringToInteger(StringSubstr(b, StringLen(prefixo))); }

void TrataConfig(string b)
  {
   if(b == "S_fechar") { FechaConfig(); return; }
   if(b == "S_fpm") { g_fontePainel  = MathMax(7,  g_fontePainel - 1);  AplicaConfig(); return; }
   if(b == "S_fpp") { g_fontePainel  = MathMin(16, g_fontePainel + 1);  AplicaConfig(); return; }
   if(b == "S_fgm") { g_fonteGrafico = MathMax(6,  g_fonteGrafico - 1); AplicaConfig(); return; }
   if(b == "S_fgp") { g_fonteGrafico = MathMin(16, g_fonteGrafico + 1); AplicaConfig(); return; }
   if(b == "S_padrao") { CfgPadrao(); g_cfgPal = -1; AplicaConfig(); Status("Cores padrão restauradas", true); return; }
   if(StringFind(b, "S_cor_") == 0)
     {
      int i = IndiceDe(b, "S_cor_");
      g_cfgPal = (g_cfgPal == i) ? -1 : i;
      AbreConfig();
      return;
     }
   if(StringFind(b, "S_pal_") == 0)
     {
      int j = IndiceDe(b, "S_pal_");
      if(g_cfgPal >= 0 && j >= 0 && j < ArraySize(g_paleta)) g_cfgCor[g_cfgPal] = g_paleta[j];
      g_cfgPal = -1;
      AplicaConfig();
      return;
     }
   if(StringFind(b, "S_menos_") == 0) { int i = IndiceDe(b, "S_menos_"); g_cfgEsp[i] = MathMax(1, g_cfgEsp[i] - 1); AplicaConfig(); return; }
   if(StringFind(b, "S_mais_") == 0)  { int i = IndiceDe(b, "S_mais_");  g_cfgEsp[i] = MathMin(5, g_cfgEsp[i] + 1); AplicaConfig(); return; }
   if(StringFind(b, "S_est_") == 0)   { int i = IndiceDe(b, "S_est_");   g_cfgEst[i] = (g_cfgEst[i] + 1) % 5;       AplicaConfig(); return; }
  }

//+------------------------------------------------------------------+
//| Estratégias                                                      |
//+------------------------------------------------------------------+
int BuscaEstrategia(string nome)
  {
   for(int i = 0; i < ArraySize(g_eNome); i++)
      if(g_eNome[i] == nome) return i;
   return -1;
  }

int GravaEstrategia(string nome, double stop, double alvo)
  {
   int i = BuscaEstrategia(nome);
   if(i < 0)
     {
      i = ArraySize(g_eNome);
      ArrayResize(g_eNome, i + 1); ArrayResize(g_eStop, i + 1); ArrayResize(g_eAlvo, i + 1);
      g_eNome[i] = nome;
     }
   g_eStop[i] = stop;
   g_eAlvo[i] = alvo;
   return i;
  }

void ApagaEstrategia(int idx)
  {
   int n = ArraySize(g_eNome);
   if(idx < 0 || idx >= n) return;
   for(int i = idx; i < n - 1; i++)
     { g_eNome[i] = g_eNome[i + 1]; g_eStop[i] = g_eStop[i + 1]; g_eAlvo[i] = g_eAlvo[i + 1]; }
   ArrayResize(g_eNome, n - 1); ArrayResize(g_eStop, n - 1); ArrayResize(g_eAlvo, n - 1);
   if(g_eSel == idx) g_eSel = -1;
   else if(g_eSel > idx) g_eSel--;
  }

void SalvaEstrategias()
  {
   int h = FileOpen(ARQ_EST, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE) { Print("Erro ao salvar estratégias: ", GetLastError()); return; }
   FileWriteString(h, "#sel;" + (g_eSel >= 0 ? g_eNome[g_eSel] : "") + "\r\n");
   for(int i = 0; i < ArraySize(g_eNome); i++)
      FileWriteString(h, g_eNome[i] + ";" + DoubleToString(g_eStop[i], 2) + ";" + DoubleToString(g_eAlvo[i], 2) + "\r\n");
   FileClose(h);
  }

void CarregaEstrategias()
  {
   ArrayResize(g_eNome, 0); ArrayResize(g_eStop, 0); ArrayResize(g_eAlvo, 0);
   g_eSel = -1;
   if(!FileIsExist(ARQ_EST))
     {
      GravaEstrategia("Padrão", InpStopPadrao, InpAlvoPadrao);
      SalvaEstrategias();
      return;
     }
   int h = FileOpen(ARQ_EST, FILE_READ | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE) return;
   string sel = "";
   while(!FileIsEnding(h))
     {
      string linha = FileReadString(h);
      StringTrimLeft(linha); StringTrimRight(linha);
      if(linha == "") continue;
      string p[];
      int n = StringSplit(linha, ';', p);
      if(n >= 1 && p[0] == "#sel") { sel = (n >= 2) ? p[1] : ""; continue; }
      if(n >= 3) GravaEstrategia(p[0], StringToDouble(p[1]), StringToDouble(p[2]));
     }
   FileClose(h);
   g_eSel = BuscaEstrategia(sel);
  }

void AtualizaEstrat()
  {
   SetTxt("estrat", g_eSel >= 0 ? g_eNome[g_eSel] : "<Nenhuma>");
   string d = "Sem stop/alvo automáticos";
   if(g_eSel >= 0)
      d = "Stop " + FormataBR(g_eStop[g_eSel], 2) + " / Alvo " + FormataBR(g_eAlvo[g_eSel], 2) + " " + NomeUnidade();
   Dica("estrat", d);
  }

void FechaLista()
  {
   ObjectsDeleteAll(0, PFX + "L_");
   g_listaAberta = false;
  }

void AbreLista()
  {
   FechaLista();
   int x = InpPainelX + MG + LBLW, w = IW - LBLW - 26, y = g_yEst + 22;
   int n = ArraySize(g_eNome);
   for(int i = -1; i < n; i++)
     {
      string nome = (i < 0) ? "<Nenhuma>" : g_eNome[i];
      Btn("L_" + (string)(i + 1), x, y + (i + 1) * 20, w, 20, nome, (i == g_eSel) ? CSel : CCampo, CTexto, 9, FONTE, 20);
     }
   g_listaH = (n + 1) * 20;
   g_listaAberta = true;
  }

void FechaEditor()
  {
   ObjectsDeleteAll(0, PFX + "E_");
   g_editorAberto = false;
  }

void AbreEditor()
  {
   FechaEditor();
   FechaConfig();
   int x = InpPainelX + PW + 4, y = g_yEst, cx = x + MG, w = ED_W - 2 * MG;
   string nome = (g_eSel >= 0) ? g_eNome[g_eSel] : "Nova";
   double stop = (g_eSel >= 0) ? g_eStop[g_eSel] : InpStopPadrao;
   double alvo = (g_eSel >= 0) ? g_eAlvo[g_eSel] : InpAlvoPadrao;
   int yy = y;

   Ret("E_fundo", x, y, ED_W, 10, CFundo, CBorda, 20);
   Ret("E_topo",  x, y, ED_W, 22, CTopo, CBorda, 20);
   Txt("E_tit", x + ED_W / 2, yy + 3, "Estratégia", CTexto, 9, ANCHOR_UPPER, FONTEB, 21);
   yy += 22 + MG;
   Txt("E_lnome", cx, yy + 4, "Nome", CTexto, 9, ANCHOR_LEFT_UPPER, FONTE, 21);
   Edt("E_nome",  cx + 40, yy, w - 40, 22, nome, ALIGN_LEFT, false, 22);
   yy += 26;
   Txt("E_lstop", cx, yy + 4, "Stop", CTexto, 9, ANCHOR_LEFT_UPPER, FONTE, 21);
   Edt("E_stop",  cx + 40, yy, w - 40, 22, DoubleToString(stop, 2), ALIGN_RIGHT, false, 22);
   yy += 26;
   Txt("E_lalvo", cx, yy + 4, "Alvo", CTexto, 9, ANCHOR_LEFT_UPPER, FONTE, 21);
   Edt("E_alvo",  cx + 40, yy, w - 40, 22, DoubleToString(alvo, 2), ALIGN_RIGHT, false, 22);
   yy += 26;
   Txt("E_unid", cx, yy, "Em " + NomeUnidade() + " (0 = sem)", CFraco, 8, ANCHOR_LEFT_UPPER, FONTE, 21);
   yy += 16;
   int w3 = (w - 8) / 3;
   Btn("E_salvar",  cx,              yy, w3, 22, "Salvar",  CVenda, clrWhite, 8, FONTEB, 22);
   Btn("E_excluir", cx + w3 + 4,     yy, w3, 22, "Excluir", CZerar, clrWhite, 8, FONTEB, 22);
   Btn("E_fechar",  cx + 2 * w3 + 8, yy, w3, 22, "Fechar",  CCinza, CCinzaTxt, 8, FONTEB, 22);
   yy += 22 + MG;

   g_edH = yy - y;
   ObjectSetInteger(0, PFX + "E_fundo", OBJPROP_YSIZE, ZZ(g_edH));
   g_editorAberto = true;
  }

void SalvaDoEditor()
  {
   string nome = ObjectGetString(0, PFX + "E_nome", OBJPROP_TEXT);
   StringReplace(nome, ";", " ");
   StringTrimLeft(nome); StringTrimRight(nome);
   if(nome == "" || nome == "<Nenhuma>") { Status("Dê um nome à estratégia", false); return; }
   double stop = LeNumero("E_stop", 0), alvo = LeNumero("E_alvo", 0);
   g_eSel = GravaEstrategia(nome, stop, alvo);
   SalvaEstrategias();
   FechaEditor();
   AtualizaEstrat();
   Status("Estratégia salva: " + nome, true);
  }

void ExcluiDoEditor()
  {
   string nome = ObjectGetString(0, PFX + "E_nome", OBJPROP_TEXT);
   int i = BuscaEstrategia(nome);
   if(i < 0) { Status("Estratégia não encontrada", false); return; }
   ApagaEstrategia(i);
   SalvaEstrategias();
   FechaEditor();
   AtualizaEstrat();
   Status("Estratégia excluída: " + nome, true);
  }

//+------------------------------------------------------------------+
//| Resultado e Ponto de Cobertura                                   |
//+------------------------------------------------------------------+
datetime InicioDoDia()
  {
   datetime agora = TimeCurrent();
   return agora - (agora % 86400);
  }

//--- Cobertura acumulada: começa na data do parâmetro ou no último "recomeçar" (o mais recente)
string   GvCobIni() { return PFX + "cobini_" + (string)AccountInfoInteger(ACCOUNT_LOGIN) + "_" + _Symbol; }
datetime InicioCobertura()
  {
   datetime ini = InpCobDesde;
   if(GlobalVariableCheck(GvCobIni())) ini = (datetime)MathMax((double)ini, GlobalVariableGet(GvCobIni()));
   return ini;
  }

//--- resultado realizado hoje no ativo (saídas); custos do dia em g_custo*
double RealizadoDia() { return Realizado(InicioDoDia(), g_custoCom, g_custoTaxa, g_custoSwap); }

//--- resultado bruto realizado no ativo (saídas) desde "de", e os custos de todos os negócios
double Realizado(datetime de, double &com, double &taxa, double &swap)
  {
   com = 0; taxa = 0; swap = 0;
   if(!HistorySelect(de, TimeCurrent() + 86400)) return 0;
   double r = 0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong tk = HistoryDealGetTicket(i);
      if(tk == 0 || HistoryDealGetString(tk, DEAL_SYMBOL) != _Symbol) continue;
      long tipo = HistoryDealGetInteger(tk, DEAL_TYPE);
      if(tipo != DEAL_TYPE_BUY && tipo != DEAL_TYPE_SELL) continue;
      long entry = HistoryDealGetInteger(tk, DEAL_ENTRY);
      if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_INOUT || entry == DEAL_ENTRY_OUT_BY)
         r += HistoryDealGetDouble(tk, DEAL_PROFIT);
      //--- custos de todos os negócios do período (entrada e saída)
      com  += HistoryDealGetDouble(tk, DEAL_COMMISSION);
      taxa += HistoryDealGetDouble(tk, DEAL_FEE);
      swap += HistoryDealGetDouble(tk, DEAL_SWAP);
     }
   return r;
  }

//--- S = lotes líquidos com sinal (+comprado / -vendido), E = soma(sinal*lotes*preço),
//--- U = aberto bruto (só preço), W = swap das posições abertas
void SomaPosicoes(double &S, double &E, double &U, double &W)
  {
   S = 0; E = 0; U = 0; W = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      double v = PositionGetDouble(POSITION_VOLUME);
      double p = PositionGetDouble(POSITION_PRICE_OPEN);
      int    d = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      S += d * v;
      E += d * v * p;
      U += PositionGetDouble(POSITION_PROFIT);
      W += PositionGetDouble(POSITION_SWAP);
     }
  }

double PosicaoLiquida()
  {
   double S, E, U, W;
   SomaPosicoes(S, E, U, W);
   return S;
  }

int PosicoesNoAtivo()
  {
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PositionGetTicket(i) != 0 && PositionGetString(POSITION_SYMBOL) == _Symbol) n++;
   return n;
  }

void LinhaPC(double preco, double S, double totalRef, string rotulo, string explica)
  {
   string n = PFX + "PC";
   if(ObjectFind(0, n) < 0)
     {
      ObjectCreate(0, n, OBJ_HLINE, 0, 0, preco);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, n, OBJPROP_BACK, false);
     }
   ObjectSetInteger(0, n, OBJPROP_COLOR, g_cfgCor[CFG_PC]);
   ObjectSetInteger(0, n, OBJPROP_STYLE, g_cfgEst[CFG_PC]);
   ObjectSetInteger(0, n, OBJPROP_WIDTH, g_cfgEsp[CFG_PC]);
   ObjectSetDouble(0, n, OBJPROP_PRICE, preco);
   string desc = "Cobertura " + DoubleToString(preco, _Digits);
   ObjectSetString(0, n, OBJPROP_TOOLTIP, desc + " (" + explica + " zera neste preço)");

   string t = PFX + "PCtxt";
   datetime tempo = iTime(_Symbol, _Period, 0);
   if(ObjectFind(0, t) < 0)
     {
      ObjectCreate(0, t, OBJ_TEXT, 0, tempo, preco);
      ObjectSetInteger(0, t, OBJPROP_ANCHOR, ANCHOR_RIGHT_LOWER);
      ObjectSetString(0, t, OBJPROP_FONT, FONTE);
      ObjectSetInteger(0, t, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, t, OBJPROP_HIDDEN, true);
     }
   ObjectMove(0, t, 0, tempo, preco);
   ObjectSetInteger(0, t, OBJPROP_COLOR, g_cfgCor[CFG_PC]);
   ObjectSetInteger(0, t, OBJPROP_FONTSIZE, g_fonteGrafico);
   ObjectSetString(0, t, OBJPROP_TEXT, desc);

   //--- abaixo da linha: resultado (do dia ou acumulado) e distância do preço atual até a cobertura
   double atual = (S > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   string dist = "";
   double um = Distancia(1.0);
   if(atual > 0 && um > 0)
     {
      int dig = (InpUnidade == UNIDADE_PRECO) ? _Digits : 0;
      dist = "   (" + FormataBR(MathAbs(atual - preco) / um, dig) + " " + NomeUnidade() + ")";
     }
   string r = PFX + "PCres";
   if(ObjectFind(0, r) < 0)
     {
      ObjectCreate(0, r, OBJ_TEXT, 0, tempo, preco);
      ObjectSetInteger(0, r, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
      ObjectSetString(0, r, OBJPROP_FONT, FONTEB);
      ObjectSetInteger(0, r, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, r, OBJPROP_HIDDEN, true);
     }
   ObjectMove(0, r, 0, tempo, preco);
   ObjectSetInteger(0, r, OBJPROP_FONTSIZE, g_fonteGrafico);
   ObjectSetInteger(0, r, OBJPROP_COLOR, totalRef < -0.004 ? CNegativo : CPositivo);
   ObjectSetString(0, r, OBJPROP_TEXT, rotulo + " " + (totalRef > 0.004 ? "+" : "") + Dinheiro(totalRef) + dist);
   ObjectSetString(0, r, OBJPROP_TOOLTIP, "Resultado " + explica + " (realizado + aberto) e distância do preço atual até a cobertura");
  }

void RemoveLinhaPC()
  {
   ObjectDelete(0, PFX + "PC");
   ObjectDelete(0, PFX + "PCtxt");
   ObjectDelete(0, PFX + "PCres");
  }

void AtualizaInfo()
  {
   AtualizaCabecalho();
   AtualizaServidor();

   datetime dia = InicioDoDia();
   if(dia != g_dia) { g_dia = dia; g_recalcular = true; }
   if(g_recalcular)
     {
      g_realizado = RealizadoDia();
      if(InpCobModo == COB_ACUMULADA)
        {
         double c1, c2, c3;
         g_realAcum  = Realizado(InicioCobertura(), c1, c2, c3);
         g_custoAcum = c1 + c2 + c3;
        }
      g_recalcular = false;
     }

   //--- preço acompanha o mercado até o usuário mexer no campo
   if(!g_precoManual)
     {
      double p = PrecoAtual();
      if(p > 0) { g_preco = NormalizaPreco(p); EscrevePreco(); }
     }

   //--- total financeiro e margem da ordem
   double k = ValorPorUnidade();
   SetTxt("total", (k > 0 && g_preco > 0) ? FormataBR(g_preco * k * g_qtd, 2) : "-");
   double marg = 0;
   if(g_preco > 0 && OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, g_qtd, g_preco, marg))
      SetTxt("margem", FormataBR(marg, 2));
   else
      SetTxt("margem", "-");
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(k > 0 && ask > 0 && bid > 0 && ask >= bid)
     {
      SetTxt("spread", FormataBR((ask - bid) * k * g_qtd, 2));
      Dica("spread", "Custo do spread para esta quantidade: " + FormataBR((ask - bid) / _Point, 0) + " points");
     }
   else
      SetTxt("spread", "-");

   //--- posição e resultado
   double S, E, U, W;
   SomaPosicoes(S, E, U, W);
   double total  = g_realizado + U;                              // bruto (só preço)
   double custos = g_custoCom + g_custoTaxa + g_custoSwap + W;   // normalmente negativo
   double liquido = total + custos;
   bool temPosicao = MathAbs(S) > 1e-9;

   SetTxt("vrq",   temPosicao ? FormataBR(S, VolDigits()) : "-", temPosicao ? (S > 0 ? CCompra : CVenda) : CTexto);
   SetTxt("vrab",  ValorRes(U),           CorSinal(U));
   SetTxt("vrdia", ValorRes(g_realizado), CorSinal(g_realizado));
   SetTxt("vrmed", temPosicao ? FormataBR(E / S, _Digits) : "-", CTexto);
   SetTxt("vrtot", ValorRes(total),       CorSinal(total));
   SetTxt("vrcus", ValorRes(custos),      CorSinal(custos));
   SetTxt("vrliq", ValorRes(liquido),     CorSinal(liquido));
   string dc = "Comissão " + Dinheiro(g_custoCom) + "\nTaxas " + Dinheiro(g_custoTaxa) +
               "\nSwap " + Dinheiro(g_custoSwap + W) + "\n(hoje, neste ativo, como a corretora lança)";
   Dica("vrcus", dc); Dica("lrcus", dc);

   //--- Ponto de Cobertura: R + sum(d*v*(P - e))*k = 0  =>  P = (E - R/k) / S
   //--- do dia: realizado desde a meia-noite; acumulada: desde a data escolhida (ou o último "recomeçar")
   bool   acum   = InpCobModo == COB_ACUMULADA;
   double realC  = acum ? g_realAcum : g_realizado;
   double custC  = acum ? g_custoAcum + W : custos;
   string desde  = TimeToString(InicioCobertura(), TIME_DATE | TIME_MINUTES);
   if(acum && InicioCobertura() == 0) desde = "o início do histórico";
   string explica = acum ? "acumulado desde " + desde : "do dia";
   Dica("vrpc", "Cobertura " + (acum ? "acumulada desde " + desde + ": realizado " + Dinheiro(realC) +
        (InpIncluirTaxas ? ", custos " + Dinheiro(custC) : "") : "do dia") + ". O botão ao lado recomeça a contagem agora.");
   Dica("lrpc", acum ? "Cobertura acumulada desde " + desde : "Cobertura do dia");
   if(temPosicao && k > 0)
     {
      //--- com a opção ligada, a Cobertura também paga os custos do período
      double R  = realC + (InpIncluirTaxas ? custC : 0);
      double pc = (E - R / k) / S;
      SetTxt("vrpc", FormataBR(pc, _Digits), g_cfgCor[CFG_PC]);
      double ref = realC + U + (InpIncluirTaxas ? custC : 0);
      if(InpMostrarPC) LinhaPC(pc, S, ref, acum ? "Acum." : "Dia", explica); else RemoveLinhaPC();
     }
   else
     {
      SetTxt("vrpc", "-", CTexto);
      RemoveLinhaPC();
     }

   RotulosNiveis();

   //--- margem da conta
   double mu = AccountInfoDouble(ACCOUNT_MARGIN);
   double nivel = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   SetTxt("vrmu", Dinheiro(mu), CTexto);
   SetTxt("vrml", Dinheiro(AccountInfoDouble(ACCOUNT_MARGIN_FREE)), CTexto);
   SetTxt("vrnm", (mu > 0 && nivel > 0) ? FormataBR(nivel, 2) + " %" : "-", CTexto);
  }

//+------------------------------------------------------------------+
//| Envio de ordens                                                  |
//+------------------------------------------------------------------+
bool PodeOperar()
  {
   if(g_travado)  { Status("Boleta travada (cadeado)", false); return false; }
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
     { Status("Ligue o botão Algo Trading do MT5", false); return false; }
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))
     { Status("Permita Algo Trading nas propriedades do EA", false); return false; }
   return true;
  }

bool LimiteOk(double vol, int dir, bool checaOrdem = true)
  {
   if(vol <= 0) { Status("Quantidade inválida", false); return false; }
   if(checaOrdem && vol > InpMaxLotes + 1e-9)
     { Status("Qtd acima do máximo (" + FormataBR(InpMaxLotes, VolDigits()) + ")", false); return false; }
   if(MathAbs(PosicaoLiquida() + dir * vol) > InpMaxLotes + 1e-9)
     { Status("Posição passaria do máximo de lotes", false); return false; }
   return true;
  }

bool Bolsa()
  {
   return (ENUM_SYMBOL_TRADE_EXECUTION)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_EXEMODE) == SYMBOL_TRADE_EXECUTION_EXCHANGE;
  }

void ConfiguraFilling(bool pendente)
  {
   if(pendente && Bolsa()) trade.SetTypeFilling(ORDER_FILLING_RETURN);
   else                    trade.SetTypeFillingBySymbol(_Symbol);
  }

ENUM_ORDER_TYPE_TIME TipoValidade()
  {
   int modo = (int)SymbolInfoInteger(_Symbol, SYMBOL_EXPIRATION_MODE);
   if((modo & SYMBOL_EXPIRATION_DAY) != 0) return ORDER_TIME_DAY;
   return ORDER_TIME_GTC;
  }

bool Resultado(string acao)
  {
   uint rc = trade.ResultRetcode();
   bool ok = (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL || rc == TRADE_RETCODE_PLACED);
   if(ok) Status(acao + " OK", true);
   else   Status(acao + ": " + trade.ResultRetcodeDescription() + " (" + (string)rc + ")", false);
   return ok;
  }

void Mercado(int dir, double vol, bool checaOrdem = true)
  {
   if(!PodeOperar() || !LimiteOk(vol, dir, checaOrdem)) return;
   ConfiguraFilling(false);
   if(dir > 0) trade.Buy(vol, _Symbol, 0, 0, 0, "Boleta");
   else        trade.Sell(vol, _Symbol, 0, 0, 0, "Boleta");
   Resultado((dir > 0 ? "Compra " : "Venda ") + FormataBR(vol, VolDigits()));
  }

ENUM_ORDER_TYPE TipoPorClique(bool compra, double preco)
  {
   if(compra)
     {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      return (ask <= 0 || preco <= ask) ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_BUY_STOP;
     }
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return (bid <= 0 || preco >= bid) ? ORDER_TYPE_SELL_LIMIT : ORDER_TYPE_SELL_STOP;
  }

void EnviaPendente(ENUM_ORDER_TYPE tipo, double preco)
  {
   int dir = (tipo == ORDER_TYPE_BUY_LIMIT || tipo == ORDER_TYPE_BUY_STOP) ? 1 : -1;
   if(!PodeOperar() || !LimiteOk(g_qtd, dir)) return;

   ENUM_ORDER_TYPE envio = tipo;
   double limite = 0;
   if(InpStopLimit && (tipo == ORDER_TYPE_BUY_STOP || tipo == ORDER_TYPE_SELL_STOP))
     {
      envio  = (tipo == ORDER_TYPE_BUY_STOP) ? ORDER_TYPE_BUY_STOP_LIMIT : ORDER_TYPE_SELL_STOP_LIMIT;
      limite = NormalizaPreco(preco + dir * InpStopLimitTicks * TickSize());
     }
   //--- a ordem já vai com o stop/alvo da estratégia: o MT5 desenha as linhas e deixa arrastar
   double sl, tp;
   NiveisEstrategia(dir, (limite > 0) ? limite : preco, sl, tp);
   ConfiguraFilling(true);
   trade.OrderOpen(_Symbol, envio, g_qtd, limite, preco, sl, tp, TipoValidade(), 0, "Boleta");
   Resultado(NomeTipo(envio) + " " + FormataBR(g_qtd, VolDigits()) + " @ " + DoubleToString(preco, _Digits));
  }

//--- C Limite / V Limite pelo preço da boleta
void Limite(int dir)
  {
   double preco = NormalizaPreco(g_preco);
   if(preco <= 0) { Status("Preço inválido", false); return; }
   if(!Bolsa())
     {
      // fora da bolsa o MT5 recusa limite do lado errado do mercado
      if(dir > 0 && preco >= SymbolInfoDouble(_Symbol, SYMBOL_ASK))
        { Status("Preço acima do ask: use C Mercado", false); return; }
      if(dir < 0 && preco <= SymbolInfoDouble(_Symbol, SYMBOL_BID))
        { Status("Preço abaixo do bid: use V Mercado", false); return; }
     }
   EnviaPendente(dir > 0 ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_SELL_LIMIT, preco);
   g_precoManual = false;
  }

void CancelarOrdens()
  {
   int n = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if(trade.OrderDelete(tk)) n++;
     }
   Status(n > 0 ? "Ordens canceladas: " + (string)n : "Nenhuma ordem pendente", true);
  }

void Zerar()
  {
   if(PosicoesNoAtivo() == 0) { Status("Sem posição para zerar", true); return; }
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      ConfiguraFilling(false);
      trade.PositionClose(tk);
      Resultado("Zerar");
     }
  }

void Inverter()
  {
   double S = PosicaoLiquida();
   if(MathAbs(S) < 1e-9) { Status("Sem posição para inverter", false); return; }
   int dir = (S > 0) ? -1 : 1;
   if(ContaHedge())
     {
      Zerar();
      Mercado(dir, NormalizaVol(MathAbs(S)));
     }
   else
      Mercado(dir, NormalizaVol(2 * MathAbs(S)), false); // uma ordem só vira a posição (netting)
  }

//+------------------------------------------------------------------+
//| Stop/alvo automáticos da estratégia                              |
//+------------------------------------------------------------------+
bool Processado(ulong tk)
  {
   for(int i = 0; i < ArraySize(g_processados); i++)
      if(g_processados[i] == tk) return true;
   return false;
  }

void MarcaProcessado(ulong tk)
  {
   int n = ArraySize(g_processados);
   if(n > 500) { ArrayRemove(g_processados, 0, 250); n = ArraySize(g_processados); }
   ArrayResize(g_processados, n + 1);
   g_processados[n] = tk;
  }

//--- stop/alvo da estratégia selecionada a partir de um preço base (d = +1 compra, -1 venda)
bool NiveisEstrategia(int d, double base, double &sl, double &tp)
  {
   sl = 0; tp = 0;
   if(g_eSel < 0) return false;
   double ds = Distancia(g_eStop[g_eSel]), da = Distancia(g_eAlvo[g_eSel]);
   if(ds > 0) sl = NormalizaPreco(base - d * ds);
   if(da > 0) tp = NormalizaPreco(base + d * da);
   return (sl > 0 || tp > 0);
  }

void AplicaOCO(ulong tk, long tipo, double base)
  {
   double sl, tp;
   if(!NiveisEstrategia((tipo == POSITION_TYPE_BUY) ? 1 : -1, base, sl, tp)) return;
   trade.PositionModify(tk, sl, tp);
   Resultado("Stop/alvo (" + g_eNome[g_eSel] + ")");
  }

//--- posição já tem algum stop/alvo e eles estão do lado certo do preço de entrada
bool NiveisValidos(long tipo, double base, double sl, double tp)
  {
   if(sl == 0 && tp == 0) return false;
   int d = (tipo == POSITION_TYPE_BUY) ? 1 : -1;
   if(sl > 0 && d * (base - sl) <= 0) return false;
   if(tp > 0 && d * (tp - base) <= 0) return false;
   return true;
  }

//--- registra a posição atual sem mexer nela (ao carregar o EA)
void RegistraPosicaoAtual()
  {
   g_ocoTicket = 0; g_ocoTipo = -1; g_ocoVol = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      g_ocoTicket = tk;
      g_ocoTipo   = PositionGetInteger(POSITION_TYPE);
      g_ocoVol    = PositionGetDouble(POSITION_VOLUME);
      if(!Processado(tk)) MarcaProcessado(tk);
     }
  }

//--- netting: aplica ao abrir, aumentar ou virar a posição (sobre o preço médio)
//--- hedge:   aplica uma vez em cada posição nova que não tenha stop/alvo
void AjustaOCO()
  {
   bool hedge = ContaHedge();
   bool achou = false;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      achou = true;
      long   tipo = PositionGetInteger(POSITION_TYPE);
      double vol  = PositionGetDouble(POSITION_VOLUME);
      double base = PositionGetDouble(POSITION_PRICE_OPEN);
      if(!hedge)
        {
         bool nova     = (tk != g_ocoTicket || tipo != g_ocoTipo);
         bool aumentou = !nova && vol > g_ocoVol + 1e-9;
         g_ocoTicket = tk; g_ocoTipo = tipo; g_ocoVol = vol;
         if(nova)
           {
            //--- respeita stop/alvo que vieram da ordem pendente (inclusive se você arrastou)
            if(!NiveisValidos(tipo, base, PositionGetDouble(POSITION_SL), PositionGetDouble(POSITION_TP)))
               AplicaOCO(tk, tipo, base);
           }
         else if(aumentou)
            AplicaOCO(tk, tipo, base);   // aumentou a mão: recalcula sobre o novo preço médio
        }
      else
        {
         if(Processado(tk)) continue;
         MarcaProcessado(tk);
         if(PositionGetDouble(POSITION_SL) == 0 && PositionGetDouble(POSITION_TP) == 0)
            AplicaOCO(tk, tipo, base);
        }
     }
   if(!hedge && !achou) { g_ocoTicket = 0; g_ocoTipo = -1; g_ocoVol = 0; }
  }

//+------------------------------------------------------------------+
//| Valores em dinheiro nas linhas de stop/alvo (ordens e posições)  |
//+------------------------------------------------------------------+
void RotuloNivel(string id, datetime t, double preco, string nome, double valor, int item)
  {
   string n = PFX + id;
   ObjectCreate(0, n, OBJ_TEXT, 0, t, preco);
   ObjectSetInteger(0, n, OBJPROP_ANCHOR, ANCHOR_RIGHT_LOWER);
   ObjectSetInteger(0, n, OBJPROP_COLOR, g_cfgCor[item]);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, g_fonteGrafico);
   ObjectSetString(0, n, OBJPROP_FONT, FONTEB);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
   ObjectSetString(0, n, OBJPROP_TEXT, nome + " " + DoubleToString(preco, _Digits) + "   " +
                   (valor > 0.004 ? "+" : "") + Dinheiro(valor));
  }

void RotulosNiveis()
  {
   ObjectsDeleteAll(0, PFX + "NV_");
   double k = ValorPorUnidade();
   if(k <= 0) return;
   datetime t = iTime(_Symbol, _Period, 0);

   //--- posições: valor a partir do preço de entrada (médio no netting)
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      int    d  = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double v  = PositionGetDouble(POSITION_VOLUME), e = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      if(sl > 0) RotuloNivel("NV_p" + (string)tk + "s", t, sl, "STOP", d * (sl - e) * k * v, CFG_STOP);
      if(tp > 0) RotuloNivel("NV_p" + (string)tk + "t", t, tp, "ALVO", d * (tp - e) * k * v, CFG_ALVO);
     }

   //--- ordens pendentes: valor a partir do preço em que a ordem executa
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      ENUM_ORDER_TYPE tipo = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      int d = (tipo == ORDER_TYPE_BUY_LIMIT || tipo == ORDER_TYPE_BUY_STOP || tipo == ORDER_TYPE_BUY_STOP_LIMIT) ? 1 : -1;
      double e  = OrderGetDouble(ORDER_PRICE_STOPLIMIT);
      if(e <= 0) e = OrderGetDouble(ORDER_PRICE_OPEN);
      double v  = OrderGetDouble(ORDER_VOLUME_CURRENT);
      double sl = OrderGetDouble(ORDER_SL), tp = OrderGetDouble(ORDER_TP);
      if(sl > 0) RotuloNivel("NV_o" + (string)tk + "s", t, sl, "STOP", d * (sl - e) * k * v, CFG_STOP);
      if(tp > 0) RotuloNivel("NV_o" + (string)tk + "t", t, tp, "ALVO", d * (tp - e) * k * v, CFG_ALVO);
     }
  }

//+------------------------------------------------------------------+
//| Chart trading: Shift/Ctrl + clique                               |
//+------------------------------------------------------------------+
void LinhaPrevia(string id, double preco, int item)
  {
   string n = PFX + id;
   color c = g_cfgCor[item];
   if(ObjectFind(0, n) < 0)
     {
      ObjectCreate(0, n, OBJ_HLINE, 0, 0, preco);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
     }
   ObjectSetDouble(0, n, OBJPROP_PRICE, preco);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_STYLE, g_cfgEst[item]);
   ObjectSetInteger(0, n, OBJPROP_WIDTH, g_cfgEsp[item]);
  }

//--- rótulo grudado na linha (convertendo preço em pixel)
void RotuloPrevia(string id, int x, datetime t, double preco, string texto, color c)
  {
   int px = 0, py = 0;
   if(!ChartTimePriceToXY(0, 0, t, preco, px, py)) { ObjectDelete(0, PFX + id); return; }
   int tam = g_fonteGrafico + 1;
   TxtAbs(id, x + 14, py - (int)MathRound(tam * 2.0), texto, c, tam, FONTEB, 30);
  }

void ApagaPrevia(string id)
  {
   ObjectDelete(0, PFX + id);
   ObjectDelete(0, PFX + id + "txt");
  }

//--- prévia do Shift/Ctrl: entrada + stop e alvo da estratégia, com valores pela quantidade
void MostraPreview(double preco, ENUM_ORDER_TYPE tipo, int x, datetime t)
  {
   bool compra = (tipo == ORDER_TYPE_BUY_LIMIT || tipo == ORDER_TYPE_BUY_STOP);
   int itemEnt = compra ? CFG_ENT_C : CFG_ENT_V;
   color c = g_cfgCor[itemEnt];
   int d = compra ? 1 : -1;

   LinhaPrevia("prev", preco, itemEnt);
   RotuloPrevia("prevtxt", x, t, preco,
                NomeTipo(tipo) + "  " + FormataBR(g_qtd, VolDigits()) + " @ " + DoubleToString(preco, _Digits), c);

   double ds = (g_eSel >= 0) ? Distancia(g_eStop[g_eSel]) : 0;
   double da = (g_eSel >= 0) ? Distancia(g_eAlvo[g_eSel]) : 0;
   double k  = ValorPorUnidade();

   if(ds > 0)
     {
      double sl = NormalizaPreco(preco - d * ds);
      double perda = MathAbs(preco - sl) * k * g_qtd;
      LinhaPrevia("prevsl", sl, CFG_STOP);
      RotuloPrevia("prevsltxt", x, t, sl, "STOP " + DoubleToString(sl, _Digits) + "   " + Dinheiro(-perda), g_cfgCor[CFG_STOP]);
     }
   else ApagaPrevia("prevsl");

   if(da > 0)
     {
      double tp = NormalizaPreco(preco + d * da);
      double ganho = MathAbs(tp - preco) * k * g_qtd;
      LinhaPrevia("prevtp", tp, CFG_ALVO);
      RotuloPrevia("prevtptxt", x, t, tp, "ALVO " + DoubleToString(tp, _Digits) + "   +" + Dinheiro(ganho), g_cfgCor[CFG_ALVO]);
     }
   else ApagaPrevia("prevtp");

   g_previewVisivel = true;
   ChartRedraw();
  }

void EscondePreview()
  {
   if(!g_previewVisivel) return;
   ApagaPrevia("prev");
   ApagaPrevia("prevsl");
   ApagaPrevia("prevtp");
   g_previewVisivel = false;
   ChartRedraw();
  }

//--- estado do mouse (sparam de CHARTEVENT_MOUSE_MOVE): 1=esquerdo 4=Shift 8=Ctrl
void TrataMouse(int x, int y, int estado)
  {
   bool esq   = (estado & 1) != 0;
   bool shift = (estado & 4) != 0;
   bool ctrl  = (estado & 8) != 0;
   bool clique = esq && !g_esqAnterior;
   g_esqAnterior = esq;

   if(!InpAtalhosAtivos || g_travado || DentroDoPainel(x, y) || (shift && ctrl) || (!shift && !ctrl))
     { EscondePreview(); return; }

   long w = ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   long h = ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS, 0);
   if(x < 0 || y < 0 || x >= w || y >= h) { EscondePreview(); return; }

   int sub; datetime t; double preco;
   if(!ChartXYToTimePrice(0, x, y, sub, t, preco) || sub != 0 || preco <= 0)
     { EscondePreview(); return; }

   preco = NormalizaPreco(preco);
   ENUM_ORDER_TYPE tipo = TipoPorClique(shift, preco);
   MostraPreview(preco, tipo, x, t);
   if(clique)
     {
      EnviaPendente(tipo, preco);
      ChartRedraw();
     }
  }

//+------------------------------------------------------------------+
//| Cliques no painel                                                |
//+------------------------------------------------------------------+
void LeCampos()
  {
   g_qtd = NormalizaVol(MathMin(LeNumero("qtd", g_qtd), InpMaxLotes));
   EscreveQtd();
   double p = LeNumero("preco", g_preco);
   if(MathAbs(p - g_preco) > TickSize() / 2) { g_preco = NormalizaPreco(p); g_precoManual = true; }
   EscrevePreco();
  }

void TrataBotao(string b)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st <= 0) st = 1;

   if(b == "minbtn") { AlternaMinimizar(); return; }
   if(b == "cfgbtn") { if(g_cfgAberto) FechaConfig(); else AbreConfig(); return; }
   if(StringFind(b, "S_") == 0) { TrataConfig(b); return; }

   //--- lista de estratégias
   if(StringFind(b, "L_") == 0)
     {
      g_eSel = (int)StringToInteger(StringSubstr(b, 2)) - 1;
      FechaLista();
      SalvaEstrategias();
      AtualizaEstrat();
      Status("Estratégia: " + (g_eSel >= 0 ? g_eNome[g_eSel] : "<Nenhuma>"), true);
      return;
     }
   if(g_listaAberta && b != "estrat" && b != "estratseta") FechaLista();

   //--- editor de estratégia
   if(b == "E_salvar")  { SalvaDoEditor();  return; }
   if(b == "E_excluir") { ExcluiDoEditor(); return; }
   if(b == "E_fechar")  { FechaEditor();    return; }

   if(b == "estrat" || b == "estratseta") { if(g_listaAberta) FechaLista(); else AbreLista(); return; }
   if(b == "estmais") { if(g_editorAberto) FechaEditor(); else AbreEditor(); return; }

   //--- campos
   if(b == "preco")   { g_precoManual = true; return; }
   if(b == "precoup") { g_preco = NormalizaPreco(g_preco + TickSize()); g_precoManual = true; EscrevePreco(); return; }
   if(b == "precodn") { g_preco = NormalizaPreco(g_preco - TickSize()); g_precoManual = true; EscrevePreco(); return; }
   if(b == "qtdup")   { g_qtd = NormalizaVol(MathMin(g_qtd + st, InpMaxLotes)); EscreveQtd(); return; }
   if(b == "qtddn")   { g_qtd = NormalizaVol(g_qtd - st); EscreveQtd(); return; }
   if(b == "q1" || b == "q2" || b == "q3")
     {
      g_qtd = MathMin(QtdBotao((int)StringToInteger(StringSubstr(b, 1))), NormalizaVol(InpMaxLotes));
      EscreveQtd();
      return;
     }

   //--- conta e trava
   if(b == "conta")   { Status("Trocar conta: Arquivo > Conectar à conta", true); return; }
   if(b == "trava" || b == "trava_a" || b == "trava_c") { g_travado = !g_travado; AtualizaConta(); EscondePreview();
                        Status(g_travado ? "Boleta travada" : "Boleta liberada", !g_travado); return; }

   //--- resultado em $ ou %
   if(b == "modo_d")  { g_modoPct = false; AtualizaModo(); return; }

   //--- Cobertura acumulada: recomeça a contagem agora
   if(b == "cobini")
     {
      GlobalVariableSet(GvCobIni(), (double)TimeCurrent());
      g_recalcular = true;
      Status("Cobertura acumulada recomeça agora (" + TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES) + ")", true);
      return;
     }
   if(b == "modo_p")  { g_modoPct = true;  AtualizaModo(); return; }

   //--- ordens
   if(b == "climite")     { Limite(1);  return; }
   if(b == "vlimite")     { Limite(-1); return; }
   if(b == "cmercado")    { Mercado(1, g_qtd);  return; }
   if(b == "vmercado")    { Mercado(-1, g_qtd); return; }
   if(b == "cancelar")    { if(PodeOperar()) CancelarOrdens(); return; }
   if(b == "inverter")    { if(PodeOperar()) Inverter(); return; }
   if(b == "zerar")       { if(PodeOperar()) Zerar(); return; }
   if(b == "cancelzerar") { if(PodeOperar()) { CancelarOrdens(); Zerar(); } return; }
  }

//+------------------------------------------------------------------+
//| Eventos                                                          |
//+------------------------------------------------------------------+
int OnInit()
  {
   double qtdIni = (InpQtdPadrao > 0) ? InpQtdPadrao : VolMin();
   g_qtd     = NormalizaVol(MathMin(qtdIni, InpMaxLotes));
   g_preco   = NormalizaPreco(PrecoAtual());

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDesvio);
   trade.SetMarginMode();
   trade.LogLevel(LOG_LEVEL_ERRORS);

   g_mouseMoveAnterior = ChartGetInteger(0, CHART_EVENT_MOUSE_MOVE);
   ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, true);
   ChartSetInteger(0, CHART_SHOW_TRADE_LEVELS, true);   // linhas de ordens/stop/alvo
   ChartSetInteger(0, CHART_DRAG_TRADE_LEVELS, true);   // arrastar ordens com o mouse

   CarregaEstrategias();
   CarregaConfig();
   AplicaCorMT5();
   g_min = GlobalVariableCheck(GvMin()) && GlobalVariableGet(GvMin()) > 0;
   RegistraPosicaoAtual();
   g_recalcular = true;
   MontaPainel();
   EventSetTimer(1);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0, PFX);
   ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, g_mouseMoveAnterior);
   ChartRedraw();
  }

void OnTick()
  {
   AtualizaInfo();
  }

void OnTimer()
  {
   AtualizaInfo();
   ChartRedraw();
  }

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
  {
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD || trans.type == TRADE_TRANSACTION_HISTORY_ADD)
      g_recalcular = true;
   AjustaOCO();
   AtualizaInfo();
   ChartRedraw();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_MOUSE_MOVE)
     {
      TrataMouse((int)lparam, (int)dparam, (int)StringToInteger(sparam));
      return;
     }

   if(id == CHARTEVENT_OBJECT_CLICK && StringFind(sparam, PFX) == 0)
     {
      if(ObjectGetInteger(0, sparam, OBJPROP_TYPE) == OBJ_BUTTON)
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      string b = StringSubstr(sparam, StringLen(PFX));
      if(!g_min && b != "preco" && b != "qtd" && b != "minbtn" && b != "cfgbtn" && StringFind(b, "E_") != 0 && StringFind(b, "S_") != 0)
         LeCampos();
      TrataBotao(b);
      AtualizaInfo();
      ChartRedraw();
      return;
     }

   if(id == CHARTEVENT_OBJECT_ENDEDIT && StringFind(sparam, PFX) == 0)
     {
      string b = StringSubstr(sparam, StringLen(PFX));
      if(b == "preco" || b == "qtd") LeCampos();
      AtualizaInfo();
      ChartRedraw();
      return;
     }

   if(id == CHARTEVENT_CLICK)
     {
      //--- clique fora do painel fecha a lista de estratégias
      if(g_listaAberta && !DentroDoPainel((int)lparam, (int)dparam)) { FechaLista(); ChartRedraw(); }
      return;
     }

   if(id == CHARTEVENT_CHART_CHANGE)
     {
      AtualizaInfo();
      ChartRedraw();
     }
  }
//+------------------------------------------------------------------+
