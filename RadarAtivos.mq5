//+------------------------------------------------------------------+
//|                                                 RadarAtivos.mq5  |
//|  Melhores ativos, horários e dias para operar + alertas          |
//|  EA que NÃO opera: use num gráfico só dele.                      |
//+------------------------------------------------------------------+
#property copyright   "BoletaChartTrader5"
#property link        "https://github.com/th1agoduarte/BoletaChartTrader5"
#property version     "1.11"
#property description "Radar: escolha o dia e o horário e veja os melhores ativos; pregões das bolsas (EUA, Europa, Japão, China, Coreia...); mapa por ativo e alertas (tela, som e push). Não envia ordens."

#include <Canvas\Canvas.mqh>

enum ENUM_UNIVERSO
  {
   UNI_SEM_ACOES,   // Todos do servidor, exceto ações
   UNI_TODOS,       // Todos do servidor
   UNI_MW           // Só a Observação do Mercado
  };

input group "Análise"
input ENUM_UNIVERSO InpUniverso = UNI_SEM_ACOES; // Quais ativos analisar
input string InpSimbolos  = "";  // Lista fixa (ex.: EURUSD,XAUUSD) — se preenchida, ignora o item acima
input int    InpDias      = 60;  // Dias de histórico analisados
input int    InpTopN      = 10;  // Adicionar os N melhores à Observação do Mercado (0 = não)
input group "Janela"
input int    InpX       = 40;    // Posição X
input int    InpY       = 30;    // Posição Y
input int    InpLargura = 1040;  // Largura
input int    InpAltura  = 680;   // Altura
input int    InpFonte   = 9;     // Tamanho da fonte (escala a janela)

#define PFX      "BLA_"
#define ARQ      "RadarAlertas.txt"

#define C_FUNDO C'43,43,43'
#define C_BARRA C'30,30,30'
#define C_BORDA C'75,75,75'
#define C_CAIXA C'34,34,34'
#define C_VAZIO C'38,38,38'
#define C_ABA   C'70,70,70'
#define C_TXT   C'220,220,220'
#define C_DIM   C'165,165,165'
#define C_VERDE C'70,220,135'
#define C_VERM  C'240,90,90'
#define C_AMAR  C'235,200,80'
#define C_GRADE C'58,58,58'
#define C_ZEBRA C'48,48,48'
#define C_SEL   C'60,110,180'

string DIAS[7] = {"Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb"};

struct Ativo
  {
   string sym, grupo, tipoNome;
   int    tipo;                                   // 1 índice, 2 forex, 3 metal, 4 energia, 5 cripto, 6 outros
   bool   ok, falhou, sel0;
   int    tent;
   double rngH, sprd, efic, dir, rngD, dinH;      // mercado
   int    ops;
   double res, acerto, pf;                        // seu histórico
   double nota;
   double cel[7][24];   int celN[7][24];   double celSp[7][24];  double celD[7][24];
   double hist[7][24];  int histN[7][24];  int histW[7][24];
  };

struct Regra
  {
   string sym;
   bool   on;
   int    m[7];          // máscara de 24 bits por dia da semana (hora local)
   string ultI, ultF;
  };

CCanvas  cv;
string   g_obj = PFX + "canvas";
string   g_gv;
double   g_esc = 1;
int      g_x, g_y, g_w, g_h;
bool     g_min = false;
int      g_aba = 0, g_cur = -1, g_mapa = 0;
int      g_sel[7];
int      g_sortCol = 3, g_sortDir = -1, g_scroll = 0, g_visRows = 1;
int      g_ord[];
Ativo    g_at[];
Regra    g_rg[];
int      g_off = 0;                  // segundos: hora local − hora do servidor
datetime g_ultAnalise = 0;
string   g_moeda = "US$";
string   g_msg = "";
datetime g_msgAte = 0;
bool     g_janela = true, g_push = true, g_fim = false;
int      g_ant = 5;

int      g_btnAnt = 0, g_modo = 0, g_mx0, g_my0, g_ox, g_oy, g_ow, g_oh;
bool     g_sobre = false;
long     g_scrollChart = 1;

//--- "Por horário": dia + horas escolhidos -> melhores ativos
struct Jan { bool aberto; int n, ops, venc; double cob, rng, sp, efic, ativ, dir, din, nota, res; };
Jan      g_jan[];
int      g_ordH[];
int      g_dia = -1;                 // -1 = Seg–Sex, 0..6 = dia da semana (hora local)
int      g_hsel = 0, g_hIni = 0;     // máscara de 24 bits das horas escolhidas
int      g_filtro = 0;
int      g_sortColH = 3, g_sortDirH = -1;
int      g_rL = 0, g_rCw = 1;        // régua de horas (para arrastar)
int      g_locOff = 0;               // segundos: hora local − UTC
int      g_nLin = 0;                 // linhas da lista da aba atual (roda do mouse)
string   TIPOS[7] = {"Todos", "Índices", "Forex", "Metais", "Energia", "Cripto", "Outros"};

//--- bolsas: pregão à vista no horário local da bolsa
struct Bolsa { string nome, syms; int tz, dst, a1, f1, a2, f2; color cor; };
Bolsa    g_b[8];
string   g_bSyms[8];                 // símbolos do servidor ligados a cada bolsa

//--- ativos no gráfico de horários: os fixados (até MAXPIN) + o selecionado na tabela
#define MAXPIN 4
#define ARQPIN "RadarFixados.txt"
string   g_pin[];
int      g_chX0 = 0, g_chX1 = 0, g_chY0 = 0, g_chY1 = 0;   // área do gráfico de horários (onde soltar)
int      g_dragA = -1, g_dragX = 0, g_dragY = 0;           // g_modo 4 = arrastando ativo da tabela
bool     g_dragMov = false, g_dragCur = false;

struct Zona { int x, y, w, h; string id; };
Zona     g_z[];

#define NCOL 13
string   g_colNome[NCOL] = {"#", "Ativo", "Tipo", "Nota", "Mov./hora (pts)", "Spread méd.", "Eficiência", "Direção",
                            "Amplitude dia (pts)", "Valor/hora lote mín.", "Suas ops", "Seu resultado", "Acerto"};
int      g_colW[NCOL]    = {28, 88, 104, 48, 98, 76, 76, 62, 112, 120, 62, 96, 56};
bool     g_finalizado = false;
int      g_rodizio = 0;

//+------------------------------------------------------------------+
//| utilidades                                                       |
//+------------------------------------------------------------------+
int    S(double v) { return (int)MathRound(v * g_esc); }
uint   A(color k)  { return ColorToARGB(k, 255); }
void   Fonte(double pt, bool negrito = false) { cv.FontSet("Segoe UI", -(int)MathRound(pt * g_esc * 10), negrito ? FW_BOLD : FW_NORMAL); }
void   T(int x, int y, string s, color k, uint al = 0) { cv.TextOut(x, y, s, A(k), al); }
int    TW(string s) { return cv.TextWidth(s); }
void   Ret(int x, int y, int w, int h, color k) { if(w > 0 && h > 0) cv.FillRectangle(x, y, x + w - 1, y + h - 1, A(k)); }
void   Borda(int x, int y, int w, int h, color k) { cv.Rectangle(x, y, x + w - 1, y + h - 1, A(k)); }
void   Z(int x, int y, int w, int h, string id)
  {
   int n = ArraySize(g_z); ArrayResize(g_z, n + 1);
   g_z[n].x = x; g_z[n].y = y; g_z[n].w = w; g_z[n].h = h; g_z[n].id = id;
  }
color  CorS(double v) { return v > 0.004 ? C_VERDE : (v < -0.004 ? C_VERM : C_TXT); }

string Num(double v, int dig)
  {
   string s = DoubleToString(MathAbs(v), dig);
   int p = StringFind(s, ".");
   string ip = (p >= 0) ? StringSubstr(s, 0, p) : s;
   string r = "";
   int n = StringLen(ip);
   for(int i = 0; i < n; i++)
     {
      r += StringSubstr(ip, i, 1);
      int resto = n - 1 - i;
      if(resto > 0 && resto % 3 == 0) r += ".";
     }
   if(dig > 0) r += "," + StringSubstr(s, p + 1);
   bool neg = v < 0 && StringToDouble(DoubleToString(MathAbs(v), dig)) != 0;
   return (neg ? "-" : "") + r;
  }
string Din(double v) { return g_moeda + " " + Num(v, 2); }
string Curto(double v)
  {
   double a = MathAbs(v);
   if(a >= 1e6) return Num(v / 1e6, 1) + "M";
   if(a >= 1e4) return Num(v / 1e3, 0) + "k";
   if(a >= 1e3) return Num(v / 1e3, 1) + "k";
   return Num(v, a < 10 && a != MathRound(a) ? 1 : 0);
  }
string Corta(string s, int maxw)
  {
   if(TW(s) <= maxw) return s;
   while(StringLen(s) > 1 && TW(s + "...") > maxw) s = StringSubstr(s, 0, StringLen(s) - 1);
   return s + "...";
  }
double Ponto(string s) { double p = SymbolInfoDouble(s, SYMBOL_POINT); return p > 0 ? p : 1; }
double ValorPonto(string s)
  {
   double tv = SymbolInfoDouble(s, SYMBOL_TRADE_TICK_VALUE), ts = SymbolInfoDouble(s, SYMBOL_TRADE_TICK_SIZE);
   return (tv > 0 && ts > 0) ? tv / ts : 0;
  }
datetime Servidor() { datetime t = TimeTradeServer(); return t > 0 ? t : TimeCurrent(); }
string   HH(int h) { return StringFormat("%02dh", h % 24); }
string   Hora(datetime t) { return TimeToString(t, TIME_MINUTES); }
string   UtcLocal()
  {
   int o = (int)MathRound((double)(TimeLocal() - TimeGMT()) / 3600.0);
   return o == 0 ? "UTC" : StringFormat("UTC%+d", o);
  }
color Mistura(color a, color b, double t)
  {
   t = MathMax(0, MathMin(1, t));
   int ra = a & 0xFF, ga = (a >> 8) & 0xFF, ba = (a >> 16) & 0xFF;
   int rb = b & 0xFF, gb = (b >> 8) & 0xFF, bb = (b >> 16) & 0xFF;
   int r = (int)(ra + (rb - ra) * t), g = (int)(ga + (gb - ga) * t), bl = (int)(ba + (bb - ba) * t);
   return (color)((bl << 16) | (g << 8) | r);
  }
void Mensagem(string s) { g_msg = s; g_msgAte = TimeLocal() + 8; }

//+------------------------------------------------------------------+
//| lista de ativos                                                  |
//+------------------------------------------------------------------+
void MontaLista()
  {
   string lista[];
   if(StringLen(InpSimbolos) > 0)
     {
      string p[];
      int n = StringSplit(InpSimbolos, ',', p);
      for(int i = 0; i < n; i++)
        {
         string s = p[i]; StringTrimLeft(s); StringTrimRight(s);
         if(s == "") continue;
         SymbolSelect(s, true);
         int m = ArraySize(lista); ArrayResize(lista, m + 1); lista[m] = s;
        }
     }
   else
     {
      bool mw = (InpUniverso == UNI_MW);
      int n = SymbolsTotal(mw);
      for(int i = 0; i < n; i++)
        {
         string s = SymbolName(i, mw);
         if(SymbolInfoInteger(s, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_DISABLED) continue;
         if(InpUniverso == UNI_SEM_ACOES && EhAcao(s)) continue;
         int m = ArraySize(lista); ArrayResize(lista, m + 1); lista[m] = s;
        }
     }
   ArrayResize(g_at, ArraySize(lista));
   for(int i = 0; i < ArraySize(lista); i++)
     {
      ZeroMemory(g_at[i]);
      g_at[i].sym   = lista[i];
      g_at[i].sel0  = SymbolInfoInteger(lista[i], SYMBOL_SELECT) != 0;
      g_at[i].grupo = Grupo(lista[i]);
      Classifica(i);
     }
   LigaBolsas();
   g_finalizado = false;
   g_cur = ArraySize(g_at) > 0 ? 0 : -1;
  }

string Grupo(string s)
  {
   string p = SymbolInfoString(s, SYMBOL_PATH);
   string partes[];
   int n = StringSplit(p, '\\', partes);
   return n >= 2 ? partes[0] : (n == 1 ? partes[0] : "");
  }

bool EhAcao(string s)
  {
   string p = SymbolInfoString(s, SYMBOL_PATH);
   StringToLower(p);
   string chaves[] = {"stock", "share", "equit", "acoes", "ações", "etf"};
   for(int i = 0; i < ArraySize(chaves); i++) if(StringFind(p, chaves[i]) >= 0) return true;
   long calc = SymbolInfoInteger(s, SYMBOL_TRADE_CALC_MODE);
   return calc == SYMBOL_CALC_MODE_EXCH_STOCKS || calc == SYMBOL_CALC_MODE_EXCH_STOCKS_MOEX;
  }

int AchaAtivo(string s) { for(int i = 0; i < ArraySize(g_at); i++) if(g_at[i].sym == s) return i; return -1; }

//+------------------------------------------------------------------+
//| tipo do ativo (índice / forex / metal / energia / cripto / outros) |
//+------------------------------------------------------------------+
bool Comeca(string s, string lista)
  {
   string p[];
   int n = StringSplit(lista, ',', p);
   for(int i = 0; i < n; i++) if(p[i] != "" && StringFind(s, p[i]) == 0) return true;
   return false;
  }

string RegiaoIndice(string up)
  {
   if(Comeca(up, "JP225,JPN225,NIKKEI"))                             return "Japão";
   if(Comeca(up, "CHINA50,CN50,CHINAA50,CHINAH,CHINA"))                 return "China";
   if(Comeca(up, "HK50,HSI,HK33,HONGKONG"))                             return "Hong Kong";
   if(Comeca(up, "KOSPI,KR200,KOREA"))                                  return "Coreia";
   if(Comeca(up, "AUS200,ASX"))                                         return "Austrália";
   if(Comeca(up, "SG20,SGP,SING"))                                      return "Singapura";
   if(Comeca(up, "INDIA50,NIFTY"))                                      return "Índia";
   if(Comeca(up, "US30,US500,USTEC,US100,NAS100,US2000,SPX,DJ,NDX,DXY,VIX,USDX")) return "EUA";
   if(Comeca(up, "UK100,FTSE"))                                         return "Londres";
   if(Comeca(up, "DE40,GER40,DAX,STOXX50,EU50,EUSTX,FRANCE40,FRA40,CAC,SPAIN35,ESP35,IBEX,NL25,AEX,SWISS20,SMI,IT40,ITA40")) return "Europa";
   if(Comeca(up, "AFRICA40,SA40"))                                      return "África do Sul";
   return "";
  }

void Classifica(int i)
  {
   string s = g_at[i].sym, up = s, g = g_at[i].grupo, desc = SymbolInfoString(s, SYMBOL_DESCRIPTION);
   StringToUpper(up); StringToLower(g); StringToLower(desc);
   string reg = RegiaoIndice(up);
   int t = 6; string nome = "Outro";
   if(StringFind(g, "crypto") >= 0 || StringFind(g, "cripto") >= 0)                         { t = 5; nome = "Cripto"; }
   else if(reg != "" || StringFind(desc, "index") >= 0 || StringFind(desc, "índice") >= 0)  { t = 1; nome = "Índice" + (reg != "" ? " " + reg : ""); }
   else if(Comeca(up, "XAU,XAG,XPT,XPD,GOLD,SILVER,PLATINUM,PALLADIUM,COPPER,ALUMIN,ZINC,NICKEL,LEAD,TIN"))  { t = 3; nome = "Metal"; }
   else if(Comeca(up, "XTI,XBR,XNG,BRENT,WTI,NAT.GAS,NATGAS,NGAS,GAS,OIL,UKOIL,USOIL,CRUDE,GASOLINE,HEATING")) { t = 4; nome = "Energia"; }
   else if(Comeca(up, "COCOA,COFFEE,CORN,WHEAT,SOY,SUGAR,COTTON,OJ,CATTLE,HOGS,OATS,RICE,LUMBER"))            { t = 6; nome = "Agrícola"; }
   else
     {
      string moedas = "USD,EUR,GBP,JPY,CHF,CAD,AUD,NZD,SEK,NOK,DKK,PLN,HUF,CZK,TRY,ZAR,MXN,SGD,HKD,CNH,KRW,ILS,THB,RUB,BRL";
      long calc = SymbolInfoInteger(s, SYMBOL_TRADE_CALC_MODE);
      bool par = StringLen(up) >= 6 && StringFind(moedas, StringSubstr(up, 0, 3)) >= 0 && StringFind(moedas, StringSubstr(up, 3, 3)) >= 0;
      if(par || calc == SYMBOL_CALC_MODE_FOREX || calc == SYMBOL_CALC_MODE_FOREX_NO_LEVERAGE) { t = 2; nome = "Forex"; }
     }
   g_at[i].tipo = t;
   g_at[i].tipoNome = nome;
  }

//+------------------------------------------------------------------+
//| bolsas e horário de verão                                        |
//+------------------------------------------------------------------+
void IniBolsa(int k, string nome, string syms, int tz, int dst, int a1, int f1, int a2, int f2, color cor)
  {
   g_b[k].nome = nome; g_b[k].syms = syms; g_b[k].tz = tz; g_b[k].dst = dst;
   g_b[k].a1 = a1; g_b[k].f1 = f1; g_b[k].a2 = a2; g_b[k].f2 = f2; g_b[k].cor = cor;
  }

void IniBolsas()   // dst: 0 não tem, 1 EUA, 2 Europa, 3 Austrália; horários em minutos do dia, hora da bolsa
  {
   IniBolsa(0, "Sydney",    "AUS200,ASX",                                         10, 3, 600, 960, -1, -1, C'170,120,210');
   IniBolsa(1, "Tóquio",    "JP225,JPN225,NIKKEI",                                 9, 0, 540, 690, 750, 930, C'215,150,60');
   IniBolsa(2, "Seul",      "KOSPI,KR200,KOREA",                                   9, 0, 540, 930, -1, -1, C'215,150,60');
   IniBolsa(3, "Xangai",    "CHINA50,CN50,CHINAA50",                               8, 0, 570, 690, 780, 900, C'215,110,70');
   IniBolsa(4, "Hong Kong", "HK50,HSI,HK33",                                       8, 0, 570, 720, 780, 960, C'215,110,70');
   IniBolsa(5, "Europa",    "DE40,GER40,STOXX50,EU50,FRANCE40,FRA40,SPAIN35,ESP35,NL25,SWISS20,IT40", 1, 2, 540, 1050, -1, -1, C'80,140,225');
   IniBolsa(6, "Londres",   "UK100,FTSE",                                          0, 2, 480, 990, -1, -1, C'90,175,235');
   IniBolsa(7, "Nova York", "US500,USTEC,US30,US2000,NAS100,US100,SPX",           -5, 1, 570, 960, -1, -1, C'70,200,120');
  }

void LigaBolsas()
  {
   for(int b = 0; b < 8; b++)
     {
      g_bSyms[b] = "";
      for(int i = 0; i < ArraySize(g_at); i++)
        {
         string up = g_at[i].sym; StringToUpper(up);
         if(Comeca(up, g_b[b].syms)) g_bSyms[b] += (g_bSyms[b] == "" ? "" : " ") + g_at[i].sym;
        }
     }
  }

int      Dow(datetime t) { MqlDateTime m; TimeToStruct(t, m); return m.day_of_week; }
datetime Data(int y, int mo, int d)
  {
   if(mo > 12) { mo -= 12; y++; }
   MqlDateTime m; ZeroMemory(m); m.year = y; m.mon = mo; m.day = d;
   return StructToTime(m);
  }
datetime Domingo(int y, int mo, int n)   // n-ésimo domingo do mês (n = 1..4) ou o último (n = 0)
  {
   if(n == 0) { datetime u = Data(y, mo + 1, 1) - 86400; return u - Dow(u) * 86400; }
   datetime d1 = Data(y, mo, 1);
   return d1 + ((7 - Dow(d1)) % 7 + 7 * (n - 1)) * 86400;
  }
int OffsetBolsa(int b, datetime utc)
  {
   int o = g_b[b].tz * 3600;
   MqlDateTime m; TimeToStruct(utc, m);
   int y = m.year;
   bool v = false;
   if(g_b[b].dst == 1)      v = utc >= Domingo(y, 3, 2) + 7 * 3600 && utc < Domingo(y, 11, 1) + 6 * 3600;
   else if(g_b[b].dst == 2) v = utc >= Domingo(y, 3, 0) + 3600     && utc < Domingo(y, 10, 0) + 3600;
   else if(g_b[b].dst == 3) v = utc <  Domingo(y, 4, 1) - 8 * 3600 || utc >= Domingo(y, 10, 1) - 8 * 3600;
   return o + (v ? 3600 : 0);
  }

//--- trechos do pregão da bolsa b dentro do dia local que começa em ref (segundos desde ref)
int Segmentos(int b, datetime ref, int &ini[], int &fim[])
  {
   ArrayResize(ini, 0); ArrayResize(fim, 0);
   for(int k = -1; k <= 1; k++)
     {
      datetime E = ref + k * 86400;                 // data na bolsa
      int w = Dow(E);
      if(w == 0 || w == 6) continue;
      int off = OffsetBolsa(b, E + 12 * 3600 - g_b[b].tz * 3600);
      for(int p = 0; p < 2; p++)
        {
         int a = p == 0 ? g_b[b].a1 : g_b[b].a2, f = p == 0 ? g_b[b].f1 : g_b[b].f2;
         if(a < 0) continue;
         long s = (long)(E + a * 60 - off + g_locOff) - (long)ref, e = (long)(E + f * 60 - off + g_locOff) - (long)ref;
         s = MathMax(s, 0); e = MathMin(e, 86400);
         if(e <= s) continue;
         int n = ArraySize(ini); ArrayResize(ini, n + 1); ArrayResize(fim, n + 1);
         ini[n] = (int)s; fim[n] = (int)e;
        }
     }
   return ArraySize(ini);
  }

//--- horas (máscara) em que a bolsa fica aberta pelo menos 30 min no dia local ref
int HorasBolsa(int b, datetime ref)
  {
   int ini[], fim[], m = 0;
   int n = Segmentos(b, ref, ini, fim);
   for(int h = 0; h < 24; h++)
     {
      int c = 0;
      for(int k = 0; k < n; k++) c += MathMax(0, MathMin(fim[k], (h + 1) * 3600) - MathMax(ini[k], h * 3600));
      if(c >= 1800) m |= (1 << h);
     }
   return m;
  }

datetime HojeLocal() { datetime t = TimeLocal(); return t - t % 86400; }
//--- data local de referência para um dia da semana (-1 = Seg–Sex: hoje se dia útil, senão a próxima segunda)
datetime DataRef(int dia)
  {
   datetime h = HojeLocal();
   int w = Dow(h);
   if(dia < 0) return (w >= 1 && w <= 5) ? h : h + ((8 - w) % 7) * 86400;
   return h + ((dia - w + 7) % 7) * 86400;
  }
int MascaraDias(int dia) { return dia < 0 ? 0x3E : (1 << dia); }

//+------------------------------------------------------------------+
//| ativos no gráfico de horários                                    |
//+------------------------------------------------------------------+
int AchaPin(string s) { for(int k = 0; k < ArraySize(g_pin); k++) if(g_pin[k] == s) return k; return -1; }

void SalvaPins()
  {
   int f = FileOpen(ARQPIN, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(f == INVALID_HANDLE) return;
   for(int k = 0; k < ArraySize(g_pin); k++) FileWriteString(f, g_pin[k] + "\r\n");
   FileClose(f);
  }

void CarregaPins()
  {
   ArrayResize(g_pin, 0);
   int f = FileOpen(ARQPIN, FILE_READ | FILE_TXT | FILE_ANSI);
   if(f == INVALID_HANDLE) return;
   while(!FileIsEnding(f) && ArraySize(g_pin) < MAXPIN)
     {
      string s = FileReadString(f);
      StringTrimLeft(s); StringTrimRight(s);
      if(s != "" && AchaPin(s) < 0) { int n = ArraySize(g_pin); ArrayResize(g_pin, n + 1); g_pin[n] = s; }
     }
   FileClose(f);
  }

void Fixa(int a)
  {
   if(a < 0 || a >= ArraySize(g_at)) return;
   string s = g_at[a].sym;
   if(AchaPin(s) >= 0) return;
   string saiu = "";
   if(ArraySize(g_pin) >= MAXPIN)   // cheio: sai o mais antigo
     {
      saiu = g_pin[0];
      for(int j = 0; j < MAXPIN - 1; j++) g_pin[j] = g_pin[j + 1];
      ArrayResize(g_pin, MAXPIN - 1);
     }
   int n = ArraySize(g_pin); ArrayResize(g_pin, n + 1); g_pin[n] = s;
   SalvaPins();
   Mensagem(s + " no gráfico de horários" + (saiu != "" ? " (saiu " + saiu + ")" : ""));
  }

void Desfixa(int k)
  {
   int u = ArraySize(g_pin) - 1;
   if(k < 0 || k > u) return;
   string s = g_pin[k];
   for(int j = k; j < u; j++) g_pin[j] = g_pin[j + 1];
   ArrayResize(g_pin, u);
   SalvaPins();
   Mensagem(s + " saiu do gráfico de horários");
  }

//--- movimento médio do ativo a na hora h (local), nos dias da máscara
double HoraAtivo(int a, int dmask, int h, bool &tem)
  {
   double s = 0; int c = 0;
   for(int d = 0; d < 7; d++)
      if(((dmask >> d) & 1) != 0 && g_at[a].celN[d][h] > 0) { s += g_at[a].cel[d][h] * g_at[a].celN[d][h]; c += g_at[a].celN[d][h]; }
   tem = c >= 2;
   return tem ? s / c : 0;
  }

//--- melhores horas do ativo: as de mais movimento (20% mais altas) nos dias da máscara
int MelhoresHorasAtivo(int a, int dmask)
  {
   double v[24], ord[];
   bool   t[24];
   for(int h = 0; h < 24; h++)
     {
      bool tt; v[h] = HoraAtivo(a, dmask, h, tt); t[h] = tt;
      if(tt) { int n = ArraySize(ord); ArrayResize(ord, n + 1); ord[n] = v[h]; }
     }
   int n = ArraySize(ord);
   if(n == 0) return 0;
   ArraySort(ord);
   double lim = ord[(int)MathFloor(n * 0.8)];
   int m = 0;
   for(int h = 0; h < 24; h++) if(t[h] && v[h] >= lim) m |= (1 << h);
   for(int h = 1; h < 23; h++)   // buraco de 1 hora entre horas boas vira um bloco só
      if(((m >> h) & 1) == 0 && ((m >> (h - 1)) & 1) != 0 && ((m >> (h + 1)) & 1) != 0 && t[h]) m |= (1 << h);
   return m;
  }

//--- soltou o ativo arrastado da tabela: no gráfico fixa; sem arrastar, 2º clique abre o mapa
void Solta(int x, int y)
  {
   int lx = x - g_x, ly = y - g_y;
   if(g_dragMov) { if(g_aba == 0 && lx >= g_chX0 && lx < g_chX1 && ly >= g_chY0 && ly < g_chY1) Fixa(g_dragA); }
   else if(g_dragCur && g_dragA >= 0 && AchaPin(g_at[g_dragA].sym) >= 0) { g_aba = 1; MapaDaJanela(); SalvaEstado(); }
   else Fixa(g_dragA);
   g_dragA = -1; g_dragMov = false; g_modo = 0;
   Desenha();
  }

//+------------------------------------------------------------------+
//| análise de mercado (candles H1 e D1)                             |
//+------------------------------------------------------------------+
bool Analisa(int i)
  {
   string s = g_at[i].sym;
   if(!SymbolInfoInteger(s, SYMBOL_SELECT)) SymbolSelect(s, true);   // precisa estar selecionado para baixar candles
   MqlRates r[];
   int n = CopyRates(s, PERIOD_H1, 0, InpDias * 24, r);
   if(n < 48)
     {
      g_at[i].tent++;
      if(g_at[i].tent >= 40) { g_at[i].falhou = true; return true; }
      return false;                         // histórico ainda baixando: tenta de novo depois
     }
   double pt = Ponto(s);
   datetime limite = Servidor() - InpDias * 86400;
   for(int d = 0; d < 7; d++)
      for(int h = 0; h < 24; h++) { g_at[i].cel[d][h] = 0; g_at[i].celN[d][h] = 0; g_at[i].celSp[d][h] = 0; g_at[i].celD[d][h] = 0; }
   double sr = 0, ss = 0;
   int nn = 0;
   for(int k = 0; k < n; k++)
     {
      if(r[k].time < limite) continue;
      if(k == 0 || r[k].time - r[k - 1].time > 20 * 3600) continue;   // 1º candle após fim de semana/feriado: abertura distorce
      double rg = (r[k].high - r[k].low) / pt;
      if(rg <= 0) continue;
      MqlDateTime m; TimeToStruct(r[k].time + g_off, m);
      g_at[i].cel[m.day_of_week][m.hour]   += rg;
      g_at[i].celSp[m.day_of_week][m.hour] += r[k].spread;
      g_at[i].celD[m.day_of_week][m.hour]  += MathAbs(r[k].close - r[k].open) / (r[k].high - r[k].low);
      g_at[i].celN[m.day_of_week][m.hour]++;
      sr += rg; ss += r[k].spread; nn++;
     }
   if(nn < InpDias * 24 / 5) { g_at[i].falhou = true; return true; }   // pouco negociado no período
   for(int d = 0; d < 7; d++)
      for(int h = 0; h < 24; h++)
         if(g_at[i].celN[d][h] > 0)
           {
            g_at[i].cel[d][h]   /= g_at[i].celN[d][h];
            g_at[i].celSp[d][h] /= g_at[i].celN[d][h];
            g_at[i].celD[d][h]  /= g_at[i].celN[d][h];
           }
   g_at[i].rngH = sr / nn;
   g_at[i].sprd = ss / nn;
   if(g_at[i].sprd <= 0) g_at[i].sprd = (double)SymbolInfoInteger(s, SYMBOL_SPREAD);
   g_at[i].efic = g_at[i].sprd > 0 ? g_at[i].rngH / g_at[i].sprd : 0;
   g_at[i].dinH = g_at[i].rngH * pt * ValorPonto(s) * SymbolInfoDouble(s, SYMBOL_VOLUME_MIN);

   MqlRates d1[];
   int nd = CopyRates(s, PERIOD_D1, 0, InpDias, d1);
   double sd = 0, sdir = 0; int cd = 0;
   for(int k = 0; k < nd; k++)
     {
      double a = d1[k].high - d1[k].low;
      if(a <= 0) continue;
      sd += a / pt; sdir += MathAbs(d1[k].close - d1[k].open) / a; cd++;
     }
   g_at[i].rngD = cd > 0 ? sd / cd : 0;
   g_at[i].dir  = cd > 0 ? 100.0 * sdir / cd : 0;
   g_at[i].ok = true;
   return true;
  }

//+------------------------------------------------------------------+
//| seu histórico: operações de zerado a zerado                      |
//+------------------------------------------------------------------+
struct Aberta { string chave, sym; double liq, res; datetime abre; };

void AnalisaHistorico()
  {
   for(int i = 0; i < ArraySize(g_at); i++)
     {
      g_at[i].ops = 0; g_at[i].res = 0; g_at[i].acerto = 0; g_at[i].pf = 0;
      for(int d = 0; d < 7; d++) for(int h = 0; h < 24; h++) { g_at[i].hist[d][h] = 0; g_at[i].histN[d][h] = 0; g_at[i].histW[d][h] = 0; }
     }
   if(!HistorySelect(Servidor() - 365 * 86400, Servidor() + 86400)) return;
   bool hedge = AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING;
   Aberta ab[];
   double ganho[], perda[]; int venc[];
   int na = ArraySize(g_at);
   ArrayResize(ganho, na); ArrayResize(perda, na); ArrayResize(venc, na);
   ArrayInitialize(ganho, 0); ArrayInitialize(perda, 0); ArrayInitialize(venc, 0);
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong t = HistoryDealGetTicket(i);
      if(t == 0) continue;
      long tipo = HistoryDealGetInteger(t, DEAL_TYPE);
      if(tipo != DEAL_TYPE_BUY && tipo != DEAL_TYPE_SELL) continue;
      string sym = HistoryDealGetString(t, DEAL_SYMBOL);
      double vol = HistoryDealGetDouble(t, DEAL_VOLUME);
      if(vol <= 0) continue;
      double res = HistoryDealGetDouble(t, DEAL_PROFIT) + HistoryDealGetDouble(t, DEAL_COMMISSION)
                   + HistoryDealGetDouble(t, DEAL_FEE) + HistoryDealGetDouble(t, DEAL_SWAP);
      datetime tm = (datetime)HistoryDealGetInteger(t, DEAL_TIME);
      int d = (tipo == DEAL_TYPE_BUY) ? 1 : -1;
      string chave = hedge ? (string)HistoryDealGetInteger(t, DEAL_POSITION_ID) : sym;
      int k = -1;
      for(int j = 0; j < ArraySize(ab); j++) if(ab[j].chave == chave) { k = j; break; }
      double resto = vol;
      if(k >= 0 && ab[k].liq * d < 0)
        {
         double fecha = MathMin(resto, MathAbs(ab[k].liq));
         ab[k].liq += d * fecha;
         ab[k].res += res;
         res = 0;
         resto -= fecha;
         if(MathAbs(ab[k].liq) < 1e-9)
           {
            int a = AchaAtivo(ab[k].sym);
            if(a >= 0)
              {
               MqlDateTime m; TimeToStruct(ab[k].abre + g_off, m);
               g_at[a].ops++;
               g_at[a].res += ab[k].res;
               if(ab[k].res > 0) { venc[a]++; ganho[a] += ab[k].res; }
               else perda[a] += ab[k].res;
               g_at[a].hist[m.day_of_week][m.hour] += ab[k].res;
               g_at[a].histN[m.day_of_week][m.hour]++;
               if(ab[k].res > 0) g_at[a].histW[m.day_of_week][m.hour]++;
              }
            int u = ArraySize(ab) - 1;
            if(k != u) ab[k] = ab[u];
            ArrayResize(ab, u);
            k = -1;
           }
        }
      if(resto > 1e-9)
        {
         if(k < 0)
           {
            k = ArraySize(ab); ArrayResize(ab, k + 1);
            ab[k].chave = chave; ab[k].sym = sym; ab[k].liq = 0; ab[k].res = 0; ab[k].abre = tm;
           }
         ab[k].liq += d * resto;
         ab[k].res += res;
        }
     }
   for(int a = 0; a < na; a++)
     {
      g_at[a].acerto = g_at[a].ops > 0 ? 100.0 * venc[a] / g_at[a].ops : 0;
      g_at[a].pf = perda[a] < 0 ? ganho[a] / -perda[a] : (ganho[a] > 0 ? 3 : 0);
     }
  }

//--- nota 0–10: eficiência e direção (percentis entre os ativos) + seu histórico
void Notas()
  {
   int n = ArraySize(g_at);
   for(int i = 0; i < n; i++)
     {
      if(!g_at[i].ok) { g_at[i].nota = 0; continue; }
      double pe = 0, pd = 0; int tot = 0;
      for(int j = 0; j < n; j++)
        {
         if(!g_at[j].ok || j == i) continue;
         tot++;
         pe += g_at[j].efic < g_at[i].efic ? 1 : (g_at[j].efic == g_at[i].efic ? 0.5 : 0);
         pd += g_at[j].dir  < g_at[i].dir  ? 1 : (g_at[j].dir  == g_at[i].dir  ? 0.5 : 0);
        }
      double mercado = tot > 0 ? 0.65 * pe / tot + 0.35 * pd / tot : 0.5;
      double nota = mercado;
      if(g_at[i].ops >= 5)
        {
         double ph = 0.5 * g_at[i].acerto / 100.0 + 0.5 * MathMin(g_at[i].pf / 2.0, 1.0);
         nota = 0.7 * mercado + 0.3 * ph;
        }
      g_at[i].nota = 10.0 * nota;
     }
   Ordena();
  }

double ChaveTexto(string s)
  {
   double k = 0, f = 1;
   for(int c = 0; c < 7 && c < StringLen(s); c++) { f /= 128; k += (StringGetCharacter(s, c) % 128) * f; }
   return k;
  }

double Chave(int i)
  {
   switch(g_sortCol)
     {
      case 1:  return ChaveTexto(g_at[i].sym);
      case 2:  return ChaveTexto(g_at[i].tipoNome);
      case 3:  return g_at[i].nota;
      case 4:  return g_at[i].rngH;
      case 5:  return g_at[i].sprd;
      case 6:  return g_at[i].efic;
      case 7:  return g_at[i].dir;
      case 8:  return g_at[i].rngD;
      case 9:  return g_at[i].dinH;
      case 10: return g_at[i].ops;
      case 11: return g_at[i].res;
      case 12: return g_at[i].acerto;
     }
   return g_at[i].nota;
  }

void Ordena()
  {
   int n = ArraySize(g_at);
   ArrayResize(g_ord, n);
   if(n == 0) return;
   double k[][2];
   ArrayResize(k, n);
   for(int i = 0; i < n; i++) { k[i][0] = (g_at[i].ok ? 0 : (g_sortDir > 0 ? 1e15 : -1e15)) + Chave(i); k[i][1] = i; }
   ArraySort(k);
   for(int m = 0; m < n; m++) g_ord[m] = (int)k[g_sortDir > 0 ? m : n - 1 - m][1];
  }

int Analisados() { int c = 0; for(int i = 0; i < ArraySize(g_at); i++) if(g_at[i].ok || g_at[i].falhou) c++; return c; }

//+------------------------------------------------------------------+
//| janela (dias × horas) -> nota de cada ativo                      |
//+------------------------------------------------------------------+
double Percentil(const Jan &J[], int i, int campo)
  {
   double p = 0; int tot = 0;
   double vi = campo == 0 ? J[i].efic : (campo == 1 ? J[i].ativ : J[i].dir);
   for(int j = 0; j < ArraySize(J); j++)
     {
      if(j == i || !J[j].aberto) continue;
      double vj = campo == 0 ? J[j].efic : (campo == 1 ? J[j].ativ : J[j].dir);
      tot++;
      p += vj < vi ? 1 : (vj == vi ? 0.5 : 0);
     }
   return tot > 0 ? p / tot : 0.5;
  }

void CalculaJanela(int dmask, int hmask, Jan &J[])
  {
   int n = ArraySize(g_at);
   ArrayResize(J, n);
   int ncel = 0;
   for(int d = 0; d < 7; d++) if(((dmask >> d) & 1) != 0) for(int h = 0; h < 24; h++) if(((hmask >> h) & 1) != 0) ncel++;
   double esperado = ncel * InpDias / 7.0 * 0.8;        // ~0,8: feriados e falhas de cotação
   for(int i = 0; i < n; i++)
     {
      ZeroMemory(J[i]);
      if(!g_at[i].ok || ncel == 0) continue;
      double R = 0, Sp = 0, D = 0;
      for(int d = 0; d < 7; d++)
        {
         if(((dmask >> d) & 1) == 0) continue;
         for(int h = 0; h < 24; h++)
           {
            if(((hmask >> h) & 1) == 0) continue;
            int c = g_at[i].celN[d][h];
            J[i].n   += c;
            R        += g_at[i].cel[d][h] * c;
            Sp       += g_at[i].celSp[d][h] * c;
            D        += g_at[i].celD[d][h] * c;
            J[i].ops += g_at[i].histN[d][h];
            J[i].venc+= g_at[i].histW[d][h];
            J[i].res += g_at[i].hist[d][h];
           }
        }
      if(J[i].n == 0) continue;
      J[i].cob  = MathMin(1.0, J[i].n / MathMax(1.0, esperado));
      J[i].rng  = R / J[i].n;
      J[i].sp   = Sp / J[i].n;
      if(J[i].sp <= 0) J[i].sp = g_at[i].sprd;
      if(J[i].sp <= 0) J[i].sp = 1;
      J[i].efic = J[i].rng / J[i].sp;
      J[i].ativ = g_at[i].rngH > 0 ? 100.0 * J[i].rng / g_at[i].rngH : 0;
      J[i].dir  = 100.0 * D / J[i].n;
      J[i].din  = J[i].rng * Ponto(g_at[i].sym) * ValorPonto(g_at[i].sym) * SymbolInfoDouble(g_at[i].sym, SYMBOL_VOLUME_MIN);
      J[i].aberto = J[i].cob >= 0.5;
     }
   for(int i = 0; i < n; i++)
     {
      if(!J[i].aberto) continue;
      double mercado = 0.45 * Percentil(J, i, 0) + 0.30 * Percentil(J, i, 1) + 0.25 * Percentil(J, i, 2);
      mercado *= 0.7 + 0.3 * J[i].cob;
      double nota = mercado;
      if(J[i].ops >= 3) nota = 0.7 * mercado + 0.3 * ((double)J[i].venc / J[i].ops) * (J[i].res > 0 ? 1.0 : 0.6);
      J[i].nota = 10.0 * nota;
     }
  }

double ChaveH(int i)
  {
   switch(g_sortColH)
     {
      case 1:  return ChaveTexto(g_at[i].sym);
      case 2:  return ChaveTexto(g_at[i].tipoNome);
      case 3:  return g_jan[i].nota;
      case 4:  return g_jan[i].rng;
      case 5:  return g_jan[i].ativ;
      case 6:  return g_jan[i].sp;
      case 7:  return g_jan[i].efic;
      case 8:  return g_jan[i].dir;
      case 9:  return g_jan[i].din;
      case 10: return g_jan[i].cob;
      case 11: return g_jan[i].ops;
      case 12: return g_jan[i].res;
     }
   return g_jan[i].nota;
  }

void OrdenaH()
  {
   int n = ArraySize(g_jan);
   ArrayResize(g_ordH, n);
   if(n == 0) return;
   double k[][2];
   ArrayResize(k, n);
   for(int i = 0; i < n; i++) { k[i][0] = (g_jan[i].aberto ? 0 : (g_sortDirH > 0 ? 1e15 : -1e15)) + ChaveH(i); k[i][1] = i; }
   ArraySort(k);
   for(int m = 0; m < n; m++) g_ordH[m] = (int)k[g_sortDirH > 0 ? m : n - 1 - m][1];
  }

void Janela() { CalculaJanela(MascaraDias(g_dia), g_hsel, g_jan); OrdenaH(); }
void Atualiza() { Notas(); Janela(); }

string TextoDia(int dia) { return dia < 0 ? "Seg–Sex" : DIAS[dia]; }
string TextoJanela() { return TextoDia(g_dia) + " " + (g_hsel == 0 ? "(sem horas)" : Blocos(g_hsel)); }

void Agora()
  {
   MqlDateTime m; TimeToStruct(TimeLocal(), m);
   g_dia = m.day_of_week;
   g_hsel = (1 << m.hour) | (m.hour < 23 ? 1 << (m.hour + 1) : 0);
   g_hIni = m.hour;
  }

//+------------------------------------------------------------------+
//| regras de alerta                                                 |
//+------------------------------------------------------------------+
int AchaRegra(string s) { for(int i = 0; i < ArraySize(g_rg); i++) if(g_rg[i].sym == s) return i; return -1; }

bool Sel(const Regra &r, datetime t)
  {
   MqlDateTime m; TimeToStruct(t, m);
   return ((r.m[m.day_of_week] >> m.hour) & 1) != 0;
  }

string Blocos(int mask)
  {
   string s = "";
   int h = 0;
   while(h < 24)
     {
      if(((mask >> h) & 1) == 0) { h++; continue; }
      int ini = h;
      while(h < 24 && ((mask >> h) & 1) != 0) h++;
      s += (s == "" ? "" : ", ") + StringFormat("%dh–%dh", ini, h);
     }
   return s;
  }

string Resumo(const Regra &r)
  {
   string s = "";
   bool feito[7]; ArrayInitialize(feito, false);
   for(int d = 0; d < 7; d++)
     {
      int dd = (d + 1) % 7;                 // começa na segunda
      if(feito[dd] || r.m[dd] == 0) continue;
      string dias = "";
      int ini = -1, ult = -1;
      for(int e = d; e < 7; e++)
        {
         int ee = (e + 1) % 7;
         if(r.m[ee] == r.m[dd] && !feito[ee])
           {
            feito[ee] = true;
            if(ini >= 0 && e == ult + 1) { ult = e; continue; }
            if(ini >= 0) dias += (dias == "" ? "" : ",") + DIAS[(ini + 1) % 7] + (ult > ini ? "–" + DIAS[(ult + 1) % 7] : "");
            ini = e; ult = e;
           }
        }
      if(ini >= 0) dias += (dias == "" ? "" : ",") + DIAS[(ini + 1) % 7] + (ult > ini ? "–" + DIAS[(ult + 1) % 7] : "");
      s += (s == "" ? "" : "  |  ") + dias + " " + Blocos(r.m[dd]);
     }
   return s == "" ? "(sem horários)" : s;
  }

datetime Proxima(const Regra &r)
  {
   datetime agora = TimeLocal();
   datetime h0 = agora - agora % 3600;
   for(int k = 0; k <= 8 * 24; k++)
     {
      datetime H = h0 + k * 3600;
      if(Sel(r, H) && !Sel(r, H - 3600) && H - g_ant * 60 > agora) return H;
     }
   return 0;
  }

void SalvaRegras()
  {
   int f = FileOpen(ARQ, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(f == INVALID_HANDLE) return;
   FileWriteString(f, StringFormat("#cfg;%d;%d;%d;%d\r\n", g_janela, g_push, g_fim, g_ant));
   for(int i = 0; i < ArraySize(g_rg); i++)
     {
      string l = g_rg[i].sym + ";" + (g_rg[i].on ? "1" : "0");
      for(int d = 0; d < 7; d++) l += ";" + (string)g_rg[i].m[d];
      FileWriteString(f, l + "\r\n");
     }
   FileClose(f);
  }

void CarregaRegras()
  {
   ArrayResize(g_rg, 0);
   int f = FileOpen(ARQ, FILE_READ | FILE_TXT | FILE_ANSI);
   if(f == INVALID_HANDLE) return;
   while(!FileIsEnding(f))
     {
      string l = FileReadString(f);
      string p[];
      int n = StringSplit(l, ';', p);
      if(n >= 5 && p[0] == "#cfg")
        { g_janela = p[1] == "1"; g_push = p[2] == "1"; g_fim = p[3] == "1"; g_ant = (int)StringToInteger(p[4]); continue; }
      if(n < 9) continue;
      int k = ArraySize(g_rg); ArrayResize(g_rg, k + 1);
      g_rg[k].sym = p[0]; g_rg[k].on = p[1] == "1"; g_rg[k].ultI = ""; g_rg[k].ultF = "";
      for(int d = 0; d < 7; d++) g_rg[k].m[d] = (int)StringToInteger(p[2 + d]);
     }
   FileClose(f);
  }

void Dispara(int i, datetime H, bool inicio, bool teste = false)
  {
   string s = g_rg[i].sym;
   int sp = (int)SymbolInfoInteger(s, SYMBOL_SPREAD);
   int a = AchaAtivo(s);
   string spMed = (a >= 0 && g_at[a].ok) ? " (média " + Num(g_at[a].sprd, 0) + ")" : "";
   string msg;
   if(teste) msg = StringFormat("Radar %s: teste de alerta. Spread agora %d%s.", s, sp, spMed);
   else if(inicio)
     {
      datetime e = H;
      while(Sel(g_rg[i], e) && e - H < 24 * 3600) e += 3600;
      msg = StringFormat("Radar %s: janela de operação %s %s (até %s). Spread agora %d%s.",
                         s, g_ant > 0 ? "começa às" : "começou às", Hora(H), Hora(e), sp, spMed);
     }
   else msg = StringFormat("Radar %s: janela de operação encerrada às %s.", s, Hora(H));
   Print(msg);
   if(g_janela) Alert(msg);
   if(g_push)
     {
      if(!TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED) || !TerminalInfoInteger(TERMINAL_MQID))
         Mensagem("Push desligado: Ferramentas → Opções → Notificações (MetaQuotes ID)");
      else if(!SendNotification(msg))
         Mensagem("Push falhou (erro " + (string)GetLastError() + ")");
     }
  }

void VerificaAlertas()
  {
   datetime agora = TimeLocal();
   for(int i = 0; i < ArraySize(g_rg); i++)
     {
      if(!g_rg[i].on) continue;
      datetime t = agora + g_ant * 60;
      datetime H = t - t % 3600;
      if(t - H < 90 && Sel(g_rg[i], H) && !Sel(g_rg[i], H - 3600))
        {
         string k = (string)(long)H;
         if(g_rg[i].ultI != k) { g_rg[i].ultI = k; Dispara(i, H, true); }
        }
      if(g_fim)
        {
         datetime H2 = agora - agora % 3600;
         if(agora - H2 < 90 && !Sel(g_rg[i], H2) && Sel(g_rg[i], H2 - 3600))
           {
            string k = (string)(long)H2;
            if(g_rg[i].ultF != k) { g_rg[i].ultF = k; Dispara(i, H2, false); }
           }
        }
     }
  }

//--- seleção do mapa <-> regra do ativo atual
void CarregaSelecao()
  {
   ArrayInitialize(g_sel, 0);
   if(g_cur < 0) return;
   int r = AchaRegra(g_at[g_cur].sym);
   if(r >= 0) for(int d = 0; d < 7; d++) g_sel[d] = g_rg[r].m[d];
  }

double ValorCelula(int a, int d, int h, bool &tem)
  {
   if(g_mapa == 0) { tem = g_at[a].celN[d][h] > 0; return g_at[a].cel[d][h]; }
   tem = g_at[a].histN[d][h] > 0;
   return g_at[a].hist[d][h];
  }

void SelecionaMelhores()
  {
   if(g_cur < 0 || !g_at[g_cur].ok) return;
   double v[];
   for(int d = 0; d < 7; d++)
      for(int h = 0; h < 24; h++)
        {
         bool tem; double x = ValorCelula(g_cur, d, h, tem);
         if(tem && (g_mapa == 1 || g_at[g_cur].celN[d][h] >= 2)) { int n = ArraySize(v); ArrayResize(v, n + 1); v[n] = x; }
        }
   if(ArraySize(v) == 0) return;
   ArraySort(v);
   double lim = v[(int)MathFloor(ArraySize(v) * 0.8)];
   if(g_mapa == 1) lim = MathMax(lim, 0.01);
   ArrayInitialize(g_sel, 0);
   for(int d = 0; d < 7; d++)
      for(int h = 0; h < 24; h++)
        {
         bool tem; double x = ValorCelula(g_cur, d, h, tem);
         if(tem && x >= lim && (g_mapa == 1 || g_at[g_cur].celN[d][h] >= 2)) g_sel[d] |= (1 << h);
        }
  }

void CriaAlerta()
  {
   if(g_cur < 0) return;
   int tot = 0; for(int d = 0; d < 7; d++) tot += g_sel[d];
   if(tot == 0) { Mensagem("Selecione horários no mapa (clique nas células) antes de criar o alerta"); return; }
   string s = g_at[g_cur].sym;
   int r = AchaRegra(s);
   if(r < 0) { r = ArraySize(g_rg); ArrayResize(g_rg, r + 1); g_rg[r].sym = s; g_rg[r].ultI = ""; g_rg[r].ultF = ""; }
   g_rg[r].on = true;
   for(int d = 0; d < 7; d++) g_rg[r].m[d] = g_sel[d];
   SalvaRegras();
   Mensagem("Alerta salvo para " + s + ": " + Resumo(g_rg[r]));
  }

void CriaAlertaJanela()
  {
   if(g_cur < 0) return;
   if(g_hsel == 0) { Mensagem("Escolha as horas na régua antes de criar o alerta"); return; }
   string s = g_at[g_cur].sym;
   int r = AchaRegra(s);
   if(r < 0)
     {
      r = ArraySize(g_rg); ArrayResize(g_rg, r + 1);
      g_rg[r].sym = s; g_rg[r].ultI = ""; g_rg[r].ultF = "";
      for(int d = 0; d < 7; d++) g_rg[r].m[d] = 0;
     }
   g_rg[r].on = true;
   int dm = MascaraDias(g_dia);
   for(int d = 0; d < 7; d++) if(((dm >> d) & 1) != 0) g_rg[r].m[d] |= g_hsel;
   SalvaRegras();
   Mensagem("Alerta de " + s + ": " + Resumo(g_rg[r]));
  }

//+------------------------------------------------------------------+
//| desenho                                                          |
//+------------------------------------------------------------------+
int AlturaBarra() { return S(30); }

void Triangulo(int x, int y, int dir, color k)   // dir: 0 baixo, 1 cima, 2 esquerda, 3 direita
  {
   int a = S(8), b = S(4);
   if(dir == 0)      cv.FillTriangle(x, y, x + a, y, x + b, y + b, A(k));
   else if(dir == 1) cv.FillTriangle(x, y + b, x + a, y + b, x + b, y, A(k));
   else if(dir == 2) cv.FillTriangle(x + b, y, x + b, y + a, x, y + b, A(k));
   else              cv.FillTriangle(x, y, x, y + a, x + b, y + b, A(k));
  }

void Botao(int x, int y, int w, int h, string txt, string id, bool ativo = false)
  {
   Ret(x, y, w, h, ativo ? C_SEL : C_ABA);
   T(x + w / 2, y + h / 2, txt, C_TXT, TA_CENTER | TA_VCENTER);
   Z(x, y, w, h, id);
  }

void Check(int x, int y, string txt, bool on, string id)
  {
   int q = S(14);
   Borda(x, y, q, q, C_DIM);
   if(on) Ret(x + S(3), y + S(3), q - S(6), q - S(6), C_VERDE);
   T(x + q + S(6), y + q / 2, txt, C_TXT, TA_LEFT | TA_VCENTER);
   Z(x, y, q + S(10) + TW(txt), q, id);
  }

void Desenha()
  {
   ArrayResize(g_z, 0);
   cv.Erase(A(C_FUNDO));
   DesenhaBarra();
   if(!g_min)
     {
      int top = S(38);
      if(g_aba == 0)      DesenhaHorario(top);
      else if(g_aba == 1) DesenhaMapa(top);
      else if(g_aba == 2) DesenhaAtivos(top);
      else                DesenhaAlertas(top);
      for(int i = 0; i < 3; i++)
         cv.Line(g_w - S(4 + 4 * i), g_h - S(3), g_w - S(3), g_h - S(4 + 4 * i), A(C_DIM));
      Z(g_w - S(14), g_h - S(14), S(14), S(14), "grip");
      if(g_modo == 4 && g_dragMov && g_dragA >= 0 && g_aba == 0)
        {
         int lx = g_dragX - g_x, ly = g_dragY - g_y;
         bool sobre = lx >= g_chX0 && lx < g_chX1 && ly >= g_chY0 && ly < g_chY1;
         Borda(g_chX0 - S(3), g_chY0 - S(3), g_chX1 - g_chX0 + S(6), g_chY1 - g_chY0 + S(6), sobre ? C_VERDE : C_AMAR);
         Fonte(9, true);
         string s = g_at[g_dragA].sym + (sobre ? "  — solte para pôr no gráfico" : "  — arraste até os horários");
         int w = TW(s) + S(16), gx = lx + S(10), gy = ly - S(10);
         Ret(gx, gy, w, S(20), C_SEL);
         Borda(gx, gy, w, S(20), C_TXT);
         T(gx + S(8), gy + S(10), s, C_TXT, TA_LEFT | TA_VCENTER);
        }
     }
   Borda(0, 0, g_w, g_h, C_BORDA);
   cv.Update(true);
  }

void DesenhaBarra()
  {
   int hb = AlturaBarra();
   Ret(0, 0, g_w, hb, C_BARRA);
   Fonte(9.5);
   string abas[4] = {"Por horário", "Mapa do ativo", "Ranking geral", "Alertas"};
   int x = S(10);
   for(int i = 0; i < 4; i++)
     {
      int w = S(i == 3 ? 76 : 112);
      if(i == g_aba && !g_min) Ret(x, S(4), w, hb - S(8), C_ABA);
      T(x + w / 2, hb / 2, abas[i], (i == g_aba && !g_min) ? C_TXT : C_DIM, TA_CENTER | TA_VCENTER);
      Z(x, S(4), w, hb - S(8), "aba" + (string)i);
      x += w + S(4);
     }
   int bw = S(26), y0 = S(4), bh = hb - S(8);
   int xm = g_w - S(6) - bw;
   if(g_min) Borda(xm + S(8), y0 + S(6), bw - S(16), bh - S(12), C_TXT);
   else      cv.LineHorizontal(xm + S(8), xm + bw - S(8), y0 + bh - S(7), A(C_TXT));
   Z(xm, y0, bw, bh, "min");
   Fonte(8.5);
   string info;
   color  ci = C_DIM;
   if(g_msg != "") { info = g_msg; ci = C_VERDE; }
   else
     {
      int ativos = 0; for(int i = 0; i < ArraySize(g_rg); i++) if(g_rg[i].on) ativos++;
      info = StringFormat("%d alerta(s) ativo(s)  •  horários em %s", ativos, UtcLocal());
     }
   T(xm - S(10), hb / 2, Corta(info, xm - x - S(20)), ci, TA_RIGHT | TA_VCENTER);
  }

//--- aba Por horário ------------------------------------------------------
#define NCOLH 13
string   g_colNomeH[NCOLH] = {"#", "Ativo", "Tipo", "Nota", "Mov./hora (pts)", "vs. normal", "Spread méd.", "Eficiência",
                              "Direção", "Valor/hora lote mín.", "Aberto", "Suas ops", "Seu resultado"};
int      g_colWH[NCOLH]    = {28, 92, 112, 48, 98, 76, 76, 74, 62, 122, 58, 62, 96};

void DesenhaHorario(int top)
  {
   int x0 = S(10), y = top;
   //--- dia
   Fonte(9);
   T(x0, y + S(11), "Dia", C_DIM, TA_LEFT | TA_VCENTER);
   int x = x0 + S(30);
   int vals[8] = {-1, 1, 2, 3, 4, 5, 6, 0};
   int hoje = Dow(TimeLocal());
   for(int k = 0; k < 8; k++)
     {
      int w = S(k == 0 ? 66 : 42);
      Botao(x, y, w, S(22), TextoDia(vals[k]), "dia2:" + (string)vals[k], g_dia == vals[k]);
      if(vals[k] == hoje) Ret(x + w / 2 - S(2), y + S(18), S(4), S(2), C_AMAR);
      x += w + S(3);
     }
   x += S(10);
   Botao(x, y, S(62), S(22), "Agora", "agora");     x += S(66);
   Botao(x, y, S(70), S(22), "Dia todo", "todo");   x += S(74);
   Botao(x, y, S(62), S(22), "Limpar", "hlimpa");   x += S(70);
   Fonte(8.5);
   int n = ArraySize(g_at), feitos = Analisados();
   string st = feitos < n ? StringFormat("Analisando %d de %d ativos...", feitos, n) : "Janela: " + TextoJanela() + " (" + UtcLocal() + ")";
   T(g_w - S(10), y + S(11), Corta(st, g_w - x - S(20)), feitos < n ? C_AMAR : C_TXT, TA_RIGHT | TA_VCENTER);

   //--- régua de horas + pregões das bolsas
   int L = S(230), cw = MathMax(1, (g_w - S(12) - L) / 24), R = L + 24 * cw;
   g_rL = L; g_rCw = cw;
   int yr = y + S(30), hr = S(20), lh = S(17), yl = yr + hr + S(3), NB = 8;
   datetime ref = DataRef(g_dia);
   //--- linhas de ativos: os fixados + o selecionado na tabela (se ainda não estiver fixado)
   int ra[]; bool rp[]; string rn[];
   for(int k = 0; k < ArraySize(g_pin); k++)
     {
      int c = ArraySize(ra); ArrayResize(ra, c + 1); ArrayResize(rp, c + 1); ArrayResize(rn, c + 1);
      ra[c] = AchaAtivo(g_pin[k]); rp[c] = true; rn[c] = g_pin[k];
     }
   int NA = MathMax(1, ArraySize(ra)), sep = S(6), NTh = NB * lh + sep + NA * lh;
   Fonte(8);
   T(x0, yr + hr / 2, "Horas (" + UtcLocal() + ") — arraste para escolher", C_DIM, TA_LEFT | TA_VCENTER);
   for(int h = 0; h < 24; h++)
     {
      bool s = ((g_hsel >> h) & 1) != 0;
      if(s) Ret(L + h * cw, yl, cw, NTh, C'50,62,82');
      Ret(L + h * cw + 1, yr, cw - 2, hr, s ? C_SEL : C_CAIXA);
      T(L + h * cw + cw / 2, yr + hr / 2, (string)h, s ? C_TXT : C_DIM, TA_CENTER | TA_VCENTER);
      Z(L + h * cw, yr, cw, hr, "hr:" + (string)h);
     }
   for(int b = 0; b < NB; b++)
     {
      int yy = yl + b * lh;
      cv.LineHorizontal(L, R - 1, yy + lh - 1, A(C_GRADE));
      bool tem = g_bSyms[b] != "";
      Fonte(8.5, true);
      T(x0, yy + lh / 2, g_b[b].nome, tem ? C_TXT : C_DIM, TA_LEFT | TA_VCENTER);
      int xn = x0 + S(74);
      Fonte(8);
      T(xn, yy + lh / 2, Corta(tem ? g_bSyms[b] : "sem índice nesta corretora", L - xn - S(6)), tem ? C_DIM : C'110,110,110', TA_LEFT | TA_VCENTER);
      int ini[], fim[];
      int ns = Segmentos(b, ref, ini, fim);
      for(int k = 0; k < ns; k++)
        {
         int xa = L + (int)((long)ini[k] * cw / 3600), xf = L + (int)((long)fim[k] * cw / 3600);
         Ret(xa, yy + S(3), MathMax(1, xf - xa), lh - S(7), tem ? g_b[b].cor : Mistura(g_b[b].cor, C_FUNDO, 0.6));
        }
      Z(x0, yy, R - x0, lh, "bolsa:" + (string)b);
     }
   //--- ativos: barra no melhor horário de cada um (as horas de mais movimento nos dias escolhidos)
   color CORA[MAXPIN] = {C'235,195,80', C'90,205,215', C'225,120,175', C'160,210,90'};
   int ya = yl + NB * lh + sep, dm = MascaraDias(g_dia);
   cv.LineHorizontal(x0, R - 1, ya - sep / 2, A(C_DIM));
   g_chX0 = x0; g_chX1 = R; g_chY0 = yr; g_chY1 = ya + NA * lh;
   if(ArraySize(ra) == 0)
     {
      Fonte(8);
      T(x0, ya + lh / 2, Corta("Clique nos ativos da tabela para ver aqui o melhor horário de cada um (até 4).", R - x0), C_DIM, TA_LEFT | TA_VCENTER);
     }
   for(int r = 0; r < ArraySize(ra); r++)
     {
      int a = ra[r], yy = ya + r * lh;
      bool ok = a >= 0 && g_at[a].ok;
      color cor = CORA[r % MAXPIN];
      cv.LineHorizontal(L, R - 1, yy + lh - 1, A(C_GRADE));
      Z(x0, yy, R - x0, lh, "ativoh:" + (string)a);
      Fonte(8.5, true);
      T(x0, yy + lh / 2, Corta(rn[r], S(70)), a == g_cur ? cor : C_TXT, TA_LEFT | TA_VCENTER);
      int xn = x0 + S(74), xb = L - S(16);
      int best = ok ? MelhoresHorasAtivo(a, dm) : 0;
      string sub = a < 0 ? "fora da lista analisada" : (!g_at[a].ok ? (g_at[a].falhou ? "sem histórico" : "analisando...")
                   : (best == 0 ? "sem dados nesse dia" : "melhor " + Blocos(best)));
      Fonte(8);
      T(xn, yy + lh / 2, Corta(sub, xb - xn - S(4)), C_DIM, TA_LEFT | TA_VCENTER);
      for(int h = 0; h < 24; h++)
        {
         if(((best >> h) & 1) == 0 || (h > 0 && ((best >> (h - 1)) & 1) != 0)) continue;   // início de cada bloco
         int f = h; while(f < 23 && ((best >> (f + 1)) & 1) != 0) f++;
         Ret(L + h * cw, yy + S(3), (f - h + 1) * cw, lh - S(7), cor);
        }
      Fonte(9, true);
      T(xb + S(7), yy + lh / 2, "×", C_DIM, TA_CENTER | TA_VCENTER);
      Z(xb, yy, S(14), lh, "desfixa:" + (string)r);
     }
   if(ref == HojeLocal())
     {
      int xn = L + (int)((long)(TimeLocal() - ref) * cw / 3600);
      cv.LineVertical(xn, yr - S(2), yl + NTh, A(C_AMAR));
     }
   Fonte(7.5);
   T(R, yl + NTh + S(1), "Pregões de " + TimeToString(ref, TIME_DATE) + " (" + DIAS[Dow(ref)] + "), já com horário de verão  •  clique numa bolsa ou ativo para usar o horário dele", C'130,130,130', TA_RIGHT | TA_TOP);

   //--- filtro por tipo
   int yf = yl + NTh + S(18);
   Fonte(9);
   x = x0;
   for(int k = 0; k < 7; k++)
     {
      int w = TW(TIPOS[k]) + S(20);
      Botao(x, yf, w, S(22), TIPOS[k], "filt:" + (string)k, g_filtro == k);
      x += w + S(3);
     }

   //--- tabela
   int yt = yf + S(28), hh = S(22), rh = S(20), sbw = S(10), x1 = S(6);
   int bottom = g_h - S(56);
   Ret(x1, yt, g_w - 2 * x1, hh, C_BARRA);
   Fonte(8.5);
   x = x1;
   for(int k = 0; k < NCOLH; k++)
     {
      int w = S(g_colWH[k]);
      if(x >= g_w - x1 - sbw) break;
      Celula(x, w, yt + hh / 2, g_colNomeH[k], g_sortColH == k ? C_TXT : C_DIM, k <= 2 ? 0 : 2);
      if(g_sortColH == k && k > 0) Triangulo(x + S(2), yt + hh / 2 - S(2), g_sortDirH < 0 ? 0 : 1, C_TXT);
      if(k > 0) Z(x, yt, w, hh, "colh:" + (string)k);
      x += w;
     }
   int vis[], fechados = 0;
   for(int m = 0; m < ArraySize(g_ordH); m++)
     {
      int i = g_ordH[m];
      if(g_filtro > 0 && g_at[i].tipo != g_filtro) continue;
      if(!g_jan[i].aberto) { if(g_at[i].ok) fechados++; continue; }
      int c = ArraySize(vis); ArrayResize(vis, c + 1); vis[c] = i;
     }
   int nv = ArraySize(vis);
   g_nLin = nv;
   int y0 = yt + hh;
   g_visRows = MathMax(1, (bottom - y0) / rh);
   g_scroll = MathMax(0, MathMin(g_scroll, nv - g_visRows));
   if(g_hsel == 0 || nv == 0)
     {
      Fonte(9.5);
      string aviso = g_hsel == 0 ? "Escolha as horas na régua acima (clique ou arraste) ou clique numa bolsa."
                     : (feitos < n ? "Analisando os ativos..." : "Nenhum ativo deste tipo negocia nessa janela.");
      T(g_w / 2, y0 + S(40), aviso, C_DIM, TA_CENTER | TA_VCENTER);
     }
   for(int r = 0; r < g_visRows && g_scroll + r < nv; r++)
     {
      int i = vis[g_scroll + r];
      int yy = y0 + r * rh, yc = yy + rh / 2;
      if(i == g_cur) Ret(x1, yy, g_w - 2 * x1 - sbw, rh, C_SEL);
      else if(r % 2 == 1) Ret(x1, yy, g_w - 2 * x1 - sbw, rh, C_ZEBRA);
      Z(x1, yy, g_w - 2 * x1 - sbw, rh, "linh:" + (string)i);
      x = x1;
      for(int k = 0; k < NCOLH; k++)
        {
         int w = S(g_colWH[k]);
         if(x >= g_w - x1 - sbw) break;
         string s = "-"; color cl = C_TXT; int al = 2;
         switch(k)
           {
            case 0:  s = (string)(g_scroll + r + 1); cl = C_DIM; al = 0; break;
            case 1:  s = g_at[i].sym; al = 0; break;
            case 2:  s = g_at[i].tipoNome; cl = g_at[i].tipo == 1 ? C'120,175,240' : C_DIM; al = 0; break;
            case 3:  s = Num(g_jan[i].nota, 1); cl = g_jan[i].nota >= 7 ? C_VERDE : (g_jan[i].nota >= 4 ? C_AMAR : C_DIM); break;
            case 4:  s = Num(g_jan[i].rng, 0); break;
            case 5:  s = Num(g_jan[i].ativ, 0) + "%"; cl = g_jan[i].ativ >= 120 ? C_VERDE : (g_jan[i].ativ < 80 ? C_DIM : C_TXT); break;
            case 6:  s = Num(g_jan[i].sp, 0); break;
            case 7:  s = Num(g_jan[i].efic, 1) + "x"; break;
            case 8:  s = Num(g_jan[i].dir, 0) + "%"; break;
            case 9:  s = Din(g_jan[i].din); break;
            case 10: s = Num(100 * g_jan[i].cob, 0) + "%"; cl = C_DIM; break;
            case 11: s = g_jan[i].ops > 0 ? (string)g_jan[i].ops : "-"; cl = C_DIM; break;
            case 12: s = g_jan[i].ops > 0 ? Din(g_jan[i].res) : "-"; cl = CorS(g_jan[i].res); break;
           }
         Celula(x, w, yc, s, cl, al);
         x += w;
        }
     }
   if(nv > g_visRows)
     {
      int sx = g_w - x1 - sbw, track = bottom - y0;
      Ret(sx, y0, sbw, track, C_CAIXA);
      int th = MathMax(S(20), track * g_visRows / nv);
      int ty = y0 + (int)((double)(track - th) * g_scroll / MathMax(1, nv - g_visRows));
      Ret(sx + S(2), ty, sbw - S(4), th, C_ABA);
      Z(sx, y0, sbw, ty - y0, "pgup");
      Z(sx, ty + th, sbw, bottom - ty - th, "pgdn");
     }

   //--- rodapé: ações para o ativo selecionado
   int yb = g_h - S(50);
   Fonte(8.5);
   if(fechados > 0) T(g_w - S(10), yb + S(11), StringFormat("%d ativo(s) fechado(s) ou sem negociação nessa janela não aparecem", fechados), C'120,120,120', TA_RIGHT | TA_VCENTER);
   if(g_cur >= 0 && g_cur < n)
     {
      Fonte(9, true);
      T(x0, yb + S(11), g_at[g_cur].sym, C_TXT, TA_LEFT | TA_VCENTER);
      int xb = x0 + MathMax(S(80), TW(g_at[g_cur].sym) + S(12));
      Fonte(9);
      Botao(xb, yb, S(200), S(22), "Criar alerta nesta janela", "alertajan", true);
      Botao(xb + S(206), yb, S(150), S(22), "Ver mapa do ativo", "vermapa");
     }
   else { Fonte(8.5); T(x0, yb + S(11), "Clique num ativo para criar alerta nesta janela ou ver o mapa de horários dele.", C_DIM, TA_LEFT | TA_VCENTER); }
   Fonte(8);
   T(x0, g_h - S(18), "Nota = eficiência (mov. ÷ spread) 45% + \"vs. normal\" (quanto o ativo se mexe nessa janela em relação à média dele) 30% + direção 25%, entre os ativos abertos; com 3+ ops suas na janela, 30% vem do seu resultado.", C_DIM);
  }

//--- aba Ranking geral --------------------------------------------------
void Celula(int x, int w, int y, string s, color k, int al)
  {
   int pad = S(6);
   s = Corta(s, w - 2 * pad);
   if(al == 0)      T(x + pad, y, s, k, TA_LEFT | TA_VCENTER);
   else if(al == 1) T(x + w / 2, y, s, k, TA_CENTER | TA_VCENTER);
   else             T(x + w - pad, y, s, k, TA_RIGHT | TA_VCENTER);
  }

void DesenhaAtivos(int top)
  {
   Fonte(8.5);
   int n = ArraySize(g_at), feitos = Analisados();
   int validos = 0; for(int i = 0; i < n; i++) if(g_at[i].ok) validos++;
   g_nLin = n;
   string st = feitos < n ? StringFormat("Analisando %d de %d ativos do servidor... (os melhores vão para a Observação do Mercado no fim)", feitos, n)
                          : StringFormat("%d ativos com dados (de %d)  •  últimos %d dias  •  clique num ativo para ver os horários", validos, n, InpDias);
   T(S(10), top + S(8), st, feitos < n ? C_AMAR : C_DIM, TA_LEFT | TA_VCENTER);
   Botao(g_w - S(110), top, S(100), S(18), "Reanalisar", "reanalisa");

   int y = top + S(24), hh = S(22), rh = S(20), x0 = S(6), sbw = S(10);
   int bottom = g_h - S(44);
   Ret(x0, y, g_w - 2 * x0, hh, C_BARRA);
   int x = x0;
   for(int k = 0; k < NCOL; k++)
     {
      int w = S(g_colW[k]);
      if(x >= g_w - x0 - sbw) break;
      Celula(x, w, y + hh / 2, g_colNome[k], g_sortCol == k ? C_TXT : C_DIM, k <= 2 ? 0 : 2);
      if(g_sortCol == k && k > 0) Triangulo(x + S(2), y + hh / 2 - S(2), g_sortDir < 0 ? 0 : 1, C_TXT);
      if(k > 0) Z(x, y, w, hh, "col:" + (string)k);
      x += w;
     }
   int y0 = y + hh;
   g_visRows = MathMax(1, (bottom - y0) / rh);
   g_scroll = MathMax(0, MathMin(g_scroll, n - g_visRows));
   for(int r = 0; r < g_visRows && g_scroll + r < n; r++)
     {
      int i = g_ord[g_scroll + r];
      int yy = y0 + r * rh, yc = yy + rh / 2;
      if(i == g_cur) Ret(x0, yy, g_w - 2 * x0 - sbw, rh, C_SEL);
      else if(r % 2 == 1) Ret(x0, yy, g_w - 2 * x0 - sbw, rh, C_ZEBRA);
      Z(x0, yy, g_w - 2 * x0 - sbw, rh, "lin:" + (string)i);
      Ativo a = g_at[i];
      x = x0;
      for(int k = 0; k < NCOL; k++)
        {
         int w = S(g_colW[k]);
         if(x >= g_w - x0 - sbw) break;
         string s = "-"; color cl = C_TXT; int al = 2;
         if(k == 0) { s = (string)(g_scroll + r + 1); cl = C_DIM; al = 0; }
         else if(k == 1) { s = a.sym; al = 0; }
         else if(k == 2) { s = a.tipoNome; cl = a.tipo == 1 ? C'120,175,240' : C_DIM; al = 0; }
         else if(!a.ok) { if(k == 3) { s = a.falhou ? "sem dados" : "..."; cl = C_DIM; } else s = ""; }
         else switch(k)
           {
            case 3:  s = Num(a.nota, 1); cl = a.nota >= 7 ? C_VERDE : (a.nota >= 4 ? C_AMAR : C_DIM); break;
            case 4:  s = Num(a.rngH, 0); break;
            case 5:  s = Num(a.sprd, 0); break;
            case 6:  s = Num(a.efic, 1) + "x"; break;
            case 7:  s = Num(a.dir, 0) + "%"; break;
            case 8:  s = Num(a.rngD, 0); break;
            case 9:  s = Din(a.dinH); break;
            case 10: s = a.ops > 0 ? (string)a.ops : "-"; cl = C_DIM; break;
            case 11: s = a.ops > 0 ? Din(a.res) : "-"; cl = CorS(a.res); break;
            case 12: s = a.ops > 0 ? Num(a.acerto, 0) + "%" : "-"; break;
           }
         Celula(x, w, yc, s, cl, al);
         x += w;
        }
     }
   if(n > g_visRows)
     {
      int sx = g_w - x0 - sbw, track = bottom - y0;
      Ret(sx, y0, sbw, track, C_CAIXA);
      int th = MathMax(S(20), track * g_visRows / n);
      int ty = y0 + (int)((double)(track - th) * g_scroll / MathMax(1, n - g_visRows));
      Ret(sx + S(2), ty, sbw - S(4), th, C_ABA);
      Z(sx, y0, sbw, ty - y0, "pgup");
      Z(sx, ty + th, sbw, bottom - ty - th, "pgdn");
     }
   Fonte(8);
   T(S(10), g_h - S(34), "Nota (0–10) = eficiência e direção comparadas aos outros ativos; com 5+ operações suas no ativo, 30% vem do seu acerto e fator de lucro.", C_DIM);
   T(S(10), g_h - S(18), "Eficiência = movimento médio por hora ÷ spread médio (quanto o movimento paga o custo).  Direção = |fechamento − abertura| ÷ amplitude do dia.", C_DIM);
  }

//--- aba Horários e dias -------------------------------------------------
void DesenhaMapa(int top)
  {
   if(g_cur < 0) { Fonte(10); T(g_w / 2, g_h / 2, "Nenhum ativo na lista", C_DIM, TA_CENTER | TA_VCENTER); return; }
   Ativo a = g_at[g_cur];
   //--- seletor de ativo
   int y = top;
   Fonte(11, true);
   Ret(S(10), y, S(22), S(24), C_ABA); Triangulo(S(17), y + S(8), 2, C_TXT); Z(S(10), y, S(22), S(24), "ant");
   T(S(44), y + S(12), a.sym, C_TXT, TA_LEFT | TA_VCENTER);
   int xs = S(44) + MathMax(S(90), TW(a.sym) + S(12));
   Ret(xs, y, S(22), S(24), C_ABA); Triangulo(xs + S(9), y + S(8), 3, C_TXT); Z(xs, y, S(22), S(24), "prox");
   Fonte(9);
   int xb = xs + S(36);
   Botao(xb, y, S(96), S(24), "Mercado", "mapa0", g_mapa == 0);
   Botao(xb + S(100), y, S(110), S(24), "Meu resultado", "mapa1", g_mapa == 1);
   string sub = g_mapa == 0 ? "Movimento médio por hora (pontos), " + UtcLocal() : "Resultado das suas operações pela hora de entrada, " + UtcLocal();
   Fonte(8.5);
   T(xb + S(222), y + S(12), sub, C_DIM, TA_LEFT | TA_VCENTER);

   if(!a.ok)
     {
      Fonte(10);
      T(g_w / 2, g_h / 2, a.falhou ? "Sem histórico de candles para " + a.sym : "Analisando " + a.sym + "...", C_DIM, TA_CENTER | TA_VCENTER);
      return;
     }
   //--- mapa de calor
   int painel = S(250);
   int L = S(48), R = g_w - painel - S(16);
   int cw = (R - L) / 24, ch = S(28);
   int yh = y + S(36);
   Fonte(8);
   for(int h = 0; h < 24; h++) T(L + h * cw + cw / 2, yh, (string)h, C_DIM, TA_CENTER | TA_TOP);
   int ym = yh + S(16);
   double mn = DBL_MAX, mx = -DBL_MAX, mabs = 0;
   for(int d = 0; d < 7; d++)
      for(int h = 0; h < 24; h++)
        {
         bool tem; double v = ValorCelula(g_cur, d, h, tem);
         if(!tem) continue;
         mn = MathMin(mn, v); mx = MathMax(mx, v); mabs = MathMax(mabs, MathAbs(v));
        }
   for(int r = 0; r < 7; r++)
     {
      int d = (r + 1) % 7;                       // Seg ... Dom
      int yy = ym + r * ch;
      Fonte(9);
      T(L - S(8), yy + ch / 2, DIAS[d], C_TXT, TA_RIGHT | TA_VCENTER);
      Fonte(7.5);
      for(int h = 0; h < 24; h++)
        {
         int xx = L + h * cw;
         bool tem; double v = ValorCelula(g_cur, d, h, tem);
         color k = C_VAZIO, kt = C_DIM;
         if(tem)
           {
            if(g_mapa == 0)
              {
               double t = (mx > mn) ? (v - mn) / (mx - mn) : 0.5;
               k = Mistura(C'40,60,50', C'60,235,140', t);
               kt = t > 0.55 ? C'20,20,20' : C_TXT;
              }
            else
              {
               double t = mabs > 0 ? MathAbs(v) / mabs : 0;
               k = Mistura(C'50,50,50', v >= 0 ? C'60,235,140' : C'240,80,80', 0.25 + 0.75 * t);
               kt = t > 0.55 ? C'20,20,20' : C_TXT;
              }
           }
         Ret(xx + 1, yy + 1, cw - 2, ch - 2, k);
         if(tem)
           {
            string s = Curto(v);
            if(TW(s) <= cw - S(2)) T(xx + cw / 2, yy + ch / 2, s, kt, TA_CENTER | TA_VCENTER);
           }
         if(((g_sel[d] >> h) & 1) != 0)
           {
            Borda(xx, yy, cw, ch, C'255,255,255');
            Borda(xx + 1, yy + 1, cw - 2, ch - 2, C'255,255,255');
           }
         Z(xx, yy, cw, ch, StringFormat("cel:%d:%d", d, h));
        }
     }
   Fonte(8);
   int yl = ym + 7 * ch + S(6);
   T(L, yl, "Clique nas células para marcar os horários do alerta (clique no dia marca a linha toda).", C_DIM);
   for(int r = 0; r < 7; r++) Z(S(4), ym + r * ch, L - S(6), ch, "dia:" + (string)((r + 1) % 7));

   //--- melhores dias (barras)
   int yb = yl + S(26), hb = g_h - yb - S(30);
   if(hb > S(50))
     {
      Fonte(9, true);
      T(L, yb, g_mapa == 0 ? "Atividade por dia (mesmas horas; 100 = normal do ativo)" : "Seu resultado por dia da semana", C_TXT);
      double dv[]; bool dt[];
      double dmax = 0;
      if(g_mapa == 0) IndiceDias(g_cur, dv, dt);
      else
        {
         ArrayResize(dv, 7); ArrayResize(dt, 7);
         for(int d = 0; d < 7; d++)
           {
            double s = 0; int c = 0;
            for(int h = 0; h < 24; h++) if(a.histN[d][h] > 0) { s += a.hist[d][h]; c++; }
            dt[d] = c > 0; dv[d] = s;
           }
        }
      for(int d = 0; d < 7; d++) if(dt[d]) dmax = MathMax(dmax, MathAbs(dv[d]));
      int top2 = yb + S(22), bw = (R - L) / 7;
      int base = top2 + hb - S(40);
      Fonte(8.5);
      for(int r = 0; r < 7; r++)
        {
         int d = (r + 1) % 7;
         int xx = L + r * bw;
         T(xx + bw / 2, base + S(4), DIAS[d], C_TXT, TA_CENTER | TA_TOP);
         if(!dt[d] || dmax <= 0) continue;
         int alt = (int)((base - top2 - S(14)) * MathAbs(dv[d]) / dmax);
         Ret(xx + S(10), base - alt, bw - S(20), alt, g_mapa == 0 || dv[d] >= 0 ? C_VERDE : C_VERM);
         T(xx + bw / 2, base - alt - S(2), g_mapa == 0 ? Num(dv[d], 0) : Curto(dv[d]), C_DIM, TA_CENTER | TA_BOTTOM);
        }
     }

   //--- painel da direita: melhores horários + ações
   int px = g_w - painel - S(6), py = top + S(36);
   Ret(px, py, painel, g_h - py - S(20), C_CAIXA);
   Fonte(9, true);
   T(px + S(10), py + S(8), "Melhores horários", C_TXT);
   Fonte(8.5);
   double best[6]; int bd[6], bh[6];
   ArrayInitialize(best, -DBL_MAX); ArrayInitialize(bd, -1); ArrayInitialize(bh, -1);
   for(int d = 0; d < 7; d++)
      for(int h = 0; h < 24; h++)
        {
         bool tem; double v = ValorCelula(g_cur, d, h, tem);
         if(!tem || (g_mapa == 0 && a.celN[d][h] < 2)) continue;
         for(int k = 0; k < 6; k++)
            if(v > best[k])
              {
               for(int m = 5; m > k; m--) { best[m] = best[m - 1]; bd[m] = bd[m - 1]; bh[m] = bh[m - 1]; }
               best[k] = v; bd[k] = d; bh[k] = h;
               break;
              }
        }
   int yy2 = py + S(30);
   for(int k = 0; k < 6; k++)
     {
      if(bd[k] < 0) break;
      string l = StringFormat("%d. %s %s–%s", k + 1, DIAS[bd[k]], HH(bh[k]), HH(bh[k] + 1));
      string v = g_mapa == 0 ? Num(best[k], 0) + " pts  •  spr " + Num(a.celSp[bd[k]][bh[k]], 0) : Din(best[k]);
      T(px + S(10), yy2, l, C_TXT);
      T(px + painel - S(10), yy2, v, g_mapa == 0 ? C_DIM : CorS(best[k]), TA_RIGHT);
      yy2 += S(19);
     }
   int yb2 = MathMax(yy2 + S(14), py + S(160));
   int bw2 = painel - S(20);
   Fonte(9);
   Botao(px + S(10), yb2, bw2, S(26), "Marcar melhores horários", "melhores");          yb2 += S(32);
   Botao(px + S(10), yb2, bw2, S(26), "Limpar seleção", "limpar");                        yb2 += S(32);
   Botao(px + S(10), yb2, bw2, S(26), "Criar / atualizar alerta", "criar", true);         yb2 += S(40);
   int r = AchaRegra(a.sym);
   Fonte(8.5);
   if(r >= 0)
     {
      T(px + S(10), yb2, "Alerta atual:", C_DIM); yb2 += S(17);
      T(px + S(10), yb2, Corta(Resumo(g_rg[r]), bw2), g_rg[r].on ? C_VERDE : C_DIM); yb2 += S(17);
      datetime p = Proxima(g_rg[r]);
      if(p > 0 && g_rg[r].on) T(px + S(10), yb2, "Próximo: " + DIAS[DiaSemana(p)] + " " + Hora(p), C_DIM);
     }
   else T(px + S(10), yb2, "Sem alerta para este ativo.", C_DIM);
  }

int DiaSemana(datetime t) { MqlDateTime m; TimeToStruct(t, m); return m.day_of_week; }

//--- aba Alertas ----------------------------------------------------------
void DesenhaAlertas(int top)
  {
   int y = top + S(4);
   Fonte(9);
   Check(S(14), y, "Janela + som no MT5", g_janela, "chkjan");
   Check(S(200), y, "Push no celular", g_push, "chkpush");
   Check(S(360), y, "Avisar também no fim da janela", g_fim, "chkfim");
   int xa = S(600);
   T(xa, y + S(7), "Avisar", C_TXT, TA_LEFT | TA_VCENTER);
   xa += TW("Avisar") + S(8);
   Botao(xa, y - S(2), S(20), S(18), "–", "antm");
   T(xa + S(44), y + S(7), (string)g_ant + " min", C_TXT, TA_CENTER | TA_VCENTER);
   Botao(xa + S(68), y - S(2), S(20), S(18), "+", "antp");
   T(xa + S(96), y + S(7), "antes", C_TXT, TA_LEFT | TA_VCENTER);

   y += S(26);
   Fonte(8.5);
   bool notif = TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED) && TerminalInfoInteger(TERMINAL_MQID);
   T(S(14), y + S(6), notif ? "Push configurado no MT5." :
     "Push ainda não configurado: no MT5, Ferramentas → Opções → Notificações, marque \"Ativar notificações\" e informe o MetaQuotes ID do app do celular.",
     notif ? C_VERDE : C_AMAR, TA_LEFT | TA_VCENTER);
   y += S(22);

   int hh = S(22), rh = S(26), x0 = S(6);
   Ret(x0, y, g_w - 2 * x0, hh, C_BARRA);
   Fonte(8.5);
   T(S(16), y + hh / 2, "Ativo", C_DIM, TA_LEFT | TA_VCENTER);
   T(S(140), y + hh / 2, "Dias e horários", C_DIM, TA_LEFT | TA_VCENTER);
   T(g_w - S(330), y + hh / 2, "Próximo aviso", C_DIM, TA_LEFT | TA_VCENTER);
   y += hh;
   int n = ArraySize(g_rg);
   g_nLin = n;
   if(n == 0)
     {
      Fonte(9.5);
      T(g_w / 2, y + S(60), "Nenhum alerta. Em \"Por horário\", escolha dia e horas, clique num ativo e em \"Criar alerta nesta janela\".", C_DIM, TA_CENTER | TA_VCENTER);
      return;
     }
   g_visRows = MathMax(1, (g_h - S(20) - y) / rh);
   g_scroll = MathMax(0, MathMin(g_scroll, n - g_visRows));
   for(int r = 0; r < g_visRows && g_scroll + r < n; r++)
     {
      int i = g_scroll + r;
      int yy = y + r * rh, yc = yy + rh / 2;
      if(r % 2 == 1) Ret(x0, yy, g_w - 2 * x0, rh, C_ZEBRA);
      Fonte(9);
      int q = S(14);
      Borda(S(14), yc - q / 2, q, q, C_DIM);
      if(g_rg[i].on) Ret(S(17), yc - q / 2 + S(3), q - S(6), q - S(6), C_VERDE);
      Z(S(10), yy, S(24), rh, "on:" + (string)i);
      T(S(36), yc, g_rg[i].sym, g_rg[i].on ? C_TXT : C_DIM, TA_LEFT | TA_VCENTER);
      Fonte(8.5);
      T(S(140), yc, Corta(Resumo(g_rg[i]), g_w - S(140) - S(340)), g_rg[i].on ? C_TXT : C_DIM, TA_LEFT | TA_VCENTER);
      datetime p = Proxima(g_rg[i]);
      string ps = (!g_rg[i].on) ? "desligado" : (p > 0 ? DIAS[DiaSemana(p)] + " " + Hora(p - g_ant * 60) + " (janela " + Hora(p) + ")" : "-");
      T(g_w - S(330), yc, ps, C_DIM, TA_LEFT | TA_VCENTER);
      Fonte(8.5);
      Botao(g_w - S(176), yy + S(4), S(52), rh - S(8), "Testar", "tst:" + (string)i);
      Botao(g_w - S(120), yy + S(4), S(52), rh - S(8), "Editar", "edt:" + (string)i);
      Botao(g_w - S(64), yy + S(4), S(52), rh - S(8), "Excluir", "del:" + (string)i);
     }
  }

//+------------------------------------------------------------------+
//| janela / estado                                                  |
//+------------------------------------------------------------------+
double Assinatura() { return InpLargura * 1e5 + InpAltura * 10 + InpFonte + InpX * 1e-3 + InpY * 1e-7; }
double GV(string k, double padrao) { string n = g_gv + k; return GlobalVariableCheck(n) ? GlobalVariableGet(n) : padrao; }
void   GS(string k, double v) { GlobalVariableSet(g_gv + k, v); }
void SalvaEstado()
  {
   GS("sig", Assinatura());
   GS("x", g_x); GS("y", g_y); GS("w", g_w); GS("h", g_h);
   GS("aba", g_aba); GS("min", g_min ? 1 : 0);
  }
void AplicaGeometria()
  {
   int h = g_min ? AlturaBarra() : g_h;
   cv.Resize(g_w, h);
   ObjectSetInteger(0, g_obj, OBJPROP_XSIZE, g_w);
   ObjectSetInteger(0, g_obj, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, g_obj, OBJPROP_XDISTANCE, g_x);
   ObjectSetInteger(0, g_obj, OBJPROP_YDISTANCE, g_y);
  }
void LimitaNaTela()
  {
   int cw = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS), ch = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS, 0);
   if(cw <= 0 || ch <= 0) return;
   g_x = MathMax(0, MathMin(g_x, cw - S(120)));
   g_y = MathMax(0, MathMin(g_y, ch - AlturaBarra()));
  }
bool Dentro(int x, int y)
  {
   int h = g_min ? AlturaBarra() : g_h;
   return x >= g_x && x < g_x + g_w && y >= g_y && y < g_y + h;
  }
string ZonaEm(int lx, int ly)
  {
   for(int i = ArraySize(g_z) - 1; i >= 0; i--)
      if(lx >= g_z[i].x && lx < g_z[i].x + g_z[i].w && ly >= g_z[i].y && ly < g_z[i].y + g_z[i].h)
         return g_z[i].id;
   return "";
  }
int Arg(string z) { int p = StringFind(z, ":"); return (int)StringToInteger(StringSubstr(z, p + 1)); }

void Reanalisa()
  {
   g_off = (int)MathRound((double)(TimeLocal() - Servidor()) / 1800.0) * 1800;
   g_locOff = (int)MathRound((double)(TimeLocal() - TimeGMT()) / 1800.0) * 1800;
   for(int i = 0; i < ArraySize(g_at); i++) { g_at[i].ok = false; g_at[i].falhou = false; g_at[i].tent = 0; }
   g_ultAnalise = TimeLocal();
   g_finalizado = false;
   AnalisaHistorico();
  }

//--- 3 melhores horas (mercado) de um ativo, no fuso local
string MelhoresHoras(int a, int qtd)
  {
   double best[]; int bd[], bh[];
   ArrayResize(best, qtd); ArrayResize(bd, qtd); ArrayResize(bh, qtd);
   ArrayInitialize(best, -DBL_MAX); ArrayInitialize(bd, -1);
   for(int d = 0; d < 7; d++)
      for(int h = 0; h < 24; h++)
        {
         if(g_at[a].celN[d][h] < 2) continue;
         double v = g_at[a].cel[d][h];
         for(int k = 0; k < qtd; k++)
            if(v > best[k])
              {
               for(int m = qtd - 1; m > k; m--) { best[m] = best[m - 1]; bd[m] = bd[m - 1]; bh[m] = bh[m - 1]; }
               best[k] = v; bd[k] = d; bh[k] = h;
               break;
              }
        }
   string s = "";
   for(int k = 0; k < qtd; k++) if(bd[k] >= 0) s += (s == "" ? "" : ", ") + DIAS[bd[k]] + " " + HH(bh[k]);
   return s;
  }

//--- atividade de cada dia comparando as MESMAS horas (100 = média do ativo nessas horas)
void IndiceDias(int a, double &dv[], bool &dt[])
  {
   ArrayResize(dv, 7); ArrayResize(dt, 7);
   double hm[24];
   for(int h = 0; h < 24; h++)
     {
      double s = 0; int c = 0;
      for(int d = 0; d < 7; d++) if(g_at[a].celN[d][h] >= 2) { s += g_at[a].cel[d][h]; c++; }
      hm[h] = c > 0 ? s / c : 0;
     }
   for(int d = 0; d < 7; d++)
     {
      double s = 0; int c = 0;
      for(int h = 0; h < 24; h++) if(g_at[a].celN[d][h] >= 2 && hm[h] > 0) { s += g_at[a].cel[d][h] / hm[h]; c++; }
      dt[d] = c >= 4;
      dv[d] = c > 0 ? 100.0 * s / c : 0;
     }
  }

//--- melhor dia útil e as melhores horas na média dos dias úteis
string MelhorDia(int a)
  {
   double dv[]; bool dt[];
   IndiceDias(a, dv, dt);
   int bd = -1;
   for(int d = 1; d <= 5; d++) if(dt[d] && (bd < 0 || dv[d] > dv[bd])) bd = d;
   return bd >= 0 ? DIAS[bd] : "-";
  }

string MelhoresHorasGerais(int a, int qtd)
  {
   double hv[24]; int hc[24];
   ArrayInitialize(hv, 0); ArrayInitialize(hc, 0);
   for(int d = 1; d <= 5; d++)
      for(int h = 0; h < 24; h++) if(g_at[a].celN[d][h] > 0) { hv[h] += g_at[a].cel[d][h]; hc[h]++; }
   string s = "";
   bool usado[24]; ArrayInitialize(usado, false);
   for(int k = 0; k < qtd; k++)
     {
      int bh = -1; double bv = -1;
      for(int h = 0; h < 24; h++) if(!usado[h] && hc[h] > 0 && hv[h] / hc[h] > bv) { bv = hv[h] / hc[h]; bh = h; }
      if(bh < 0) break;
      usado[bh] = true;
      s += (s == "" ? "" : ", ") + HH(bh);
     }
   return s;
  }

//--- fim da varredura: top N na Observação do Mercado, limpa o resto, grava ranking
void Finaliza()
  {
   g_finalizado = true;
   Notas();
   int n = ArraySize(g_at);
   bool top[]; ArrayResize(top, n); ArrayInitialize(top, false);
   int c = 0;
   for(int m = 0; m < n && c < InpTopN; m++)
     {
      int i = g_ord[m];
      if(!g_at[i].ok) continue;
      top[i] = true; c++;
      SymbolSelect(g_at[i].sym, true);
     }
   if(InpUniverso != UNI_MW && StringLen(InpSimbolos) == 0)
      for(int i = 0; i < n; i++)
         if(!top[i] && !g_at[i].sel0 && AchaRegra(g_at[i].sym) < 0 && g_at[i].sym != _Symbol)
            SymbolSelect(g_at[i].sym, false);

   int f = FileOpen("RadarRanking.csv", FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(f != INVALID_HANDLE)
     {
      FileWrite(f, "Pos", "Ativo", "Tipo", "Nota", "MovHora_pts", "Spread_pts", "Eficiencia", "Direcao_pct", "AmplDia_pts",
                "ValorHora_loteMin", "Moeda", "SuasOps", "SeuResultado", "Acerto_pct", "MelhorDia", "MelhoresHoras_dias_uteis",
                "Top3_celulas", "Fuso", "Descricao");
      int pos = 0;
      for(int m = 0; m < n; m++)
        {
         int i = g_ord[m];
         if(!g_at[i].ok) continue;
         pos++;
         FileWrite(f, pos, g_at[i].sym, g_at[i].tipoNome, DoubleToString(g_at[i].nota, 1), DoubleToString(g_at[i].rngH, 0),
                   DoubleToString(g_at[i].sprd, 1), DoubleToString(g_at[i].efic, 1), DoubleToString(g_at[i].dir, 0),
                   DoubleToString(g_at[i].rngD, 0), DoubleToString(g_at[i].dinH, 2), g_moeda, g_at[i].ops,
                   DoubleToString(g_at[i].res, 2), DoubleToString(g_at[i].acerto, 0), MelhorDia(i),
                   MelhoresHorasGerais(i, 4), MelhoresHoras(i, 3), UtcLocal(), SymbolInfoString(g_at[i].sym, SYMBOL_DESCRIPTION));
        }
      FileClose(f);
     }
   GravaPorHorario();
   Janela();
   if(InpTopN > 0) Mensagem(StringFormat("Os %d melhores ativos foram adicionados à Observação do Mercado", c));
  }

//--- para cada dia e hora (local): bolsas abertas e os 5 melhores ativos
void GravaPorHorario()
  {
   int f = FileOpen("RadarPorHorario.csv", FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(f == INVALID_HANDLE) return;
   FileWrite(f, "Dia", "Hora", "Bolsas_abertas", "Top1", "Top2", "Top3", "Top4", "Top5", "Melhor_indice", "Melhor_forex", "Fuso");
   int ordem[7] = {1, 2, 3, 4, 5, 6, 0};
   Jan J[];
   for(int k = 0; k < 7; k++)
     {
      int d = ordem[k];
      datetime ref = DataRef(d);
      int hb[8];
      for(int b = 0; b < 8; b++) hb[b] = HorasBolsa(b, ref);
      for(int h = 0; h < 24; h++)
        {
         string bolsas = "";
         for(int b = 0; b < 8; b++) if(((hb[b] >> h) & 1) != 0) bolsas += (bolsas == "" ? "" : ", ") + g_b[b].nome;
         CalculaJanela(1 << d, 1 << h, J);
         int n = ArraySize(J);
         double q[][2]; int c = 0;
         ArrayResize(q, n);
         for(int i = 0; i < n; i++) if(J[i].aberto) { q[c][0] = J[i].nota; q[c][1] = i; c++; }
         ArrayResize(q, c);
         if(c > 0) ArraySort(q);
         string top[5], bi = "-", bf = "-";
         int t = 0;
         for(int m = c - 1; m >= 0; m--)
           {
            int i = (int)q[m][1];
            string e = g_at[i].sym + " " + DoubleToString(q[m][0], 1);
            if(t < 5) top[t++] = e;
            if(bi == "-" && g_at[i].tipo == 1) bi = e;
            if(bf == "-" && g_at[i].tipo == 2) bf = e;
           }
         FileWrite(f, DIAS[d], HH(h), bolsas, top[0], top[1], top[2], top[3], top[4], bi, bf, UtcLocal());
        }
     }
   FileClose(f);
  }

void Clique(int lx, int ly, int x, int y, bool ctrl)
  {
   string z = ZonaEm(lx, ly);
   if(StringFind(z, "aba") == 0)
     {
      g_aba = (int)StringToInteger(StringSubstr(z, 3)); g_scroll = 0;
      if(g_min) { g_min = false; AplicaGeometria(); }
      if(g_aba == 1) CarregaSelecao();
      SalvaEstado();
     }
   else if(z == "min")       { g_min = !g_min; AplicaGeometria(); SalvaEstado(); }
   else if(z == "reanalisa") { Reanalisa(); Mensagem("Reanalisando..."); }
   else if(StringFind(z, "col:") == 0)
     {
      int k = Arg(z);
      if(k == g_sortCol) g_sortDir = -g_sortDir; else { g_sortCol = k; g_sortDir = (k == 1 || k == 2) ? 1 : -1; }
      Ordena();
     }
   else if(StringFind(z, "lin:") == 0) { g_cur = Arg(z); g_aba = 1; CarregaSelecao(); SalvaEstado(); }
   else if(StringFind(z, "dia2:") == 0) { g_dia = Arg(z); g_scroll = 0; Janela(); }
   else if(z == "agora")  { Agora(); g_scroll = 0; Janela(); }
   else if(z == "todo")   { g_hsel = 0xFFFFFF; Janela(); }
   else if(z == "hlimpa") { g_hsel = 0; Janela(); }
   else if(StringFind(z, "hr:") == 0)
     {
      int h = Arg(z);
      if(ctrl) g_hsel ^= (1 << h);
      else     { g_hsel = 1 << h; g_hIni = h; g_modo = 3; }
      g_scroll = 0; Janela();
     }
   else if(StringFind(z, "bolsa:") == 0)
     {
      int b = Arg(z);
      int m = HorasBolsa(b, DataRef(g_dia));
      if(m == 0) Mensagem(g_b[b].nome + " não abre nesse dia");
      else
        {
         g_hsel = ctrl ? (g_hsel | m) : m; g_scroll = 0; Janela();
         Mensagem("Pregão de " + g_b[b].nome + ": " + Blocos(m) + " (" + UtcLocal() + ")" + (g_bSyms[b] != "" ? "  •  " + g_bSyms[b] : ""));
        }
     }
   else if(StringFind(z, "filt:") == 0) { g_filtro = Arg(z); g_scroll = 0; }
   else if(StringFind(z, "colh:") == 0)
     {
      int k = Arg(z);
      if(k == g_sortColH) g_sortDirH = -g_sortDirH; else { g_sortColH = k; g_sortDirH = (k == 1 || k == 2) ? 1 : -1; }
      OrdenaH();
     }
   else if(StringFind(z, "linh:") == 0)
     {
      int i = Arg(z);                                   // seleciona; arrastar para o gráfico fixa; 2º clique abre o mapa (ao soltar)
      g_dragCur = i == g_cur; g_cur = i;
      g_dragA = i; g_dragMov = false; g_mx0 = x; g_my0 = y; g_modo = 4;
     }
   else if(StringFind(z, "ativoh:") == 0)
     {
      int a = Arg(z);
      if(a >= 0 && g_at[a].ok)
        {
         int m = MelhoresHorasAtivo(a, MascaraDias(g_dia));
         if(m == 0) Mensagem(g_at[a].sym + " sem dados nesse dia");
         else
           {
            g_hsel = ctrl ? (g_hsel | m) : m; g_scroll = 0; Janela();
            Mensagem("Melhores horas de " + g_at[a].sym + ": " + Blocos(m) + " (" + UtcLocal() + ")");
           }
        }
     }
   else if(StringFind(z, "desfixa:") == 0) Desfixa(Arg(z));
   else if(StringFind(z, "fixa:") == 0)    Fixa(Arg(z));
   else if(z == "alertajan") CriaAlertaJanela();
   else if(z == "vermapa")   { g_aba = 1; MapaDaJanela(); SalvaEstado(); }
   else if(z == "pgup") g_scroll -= g_visRows;
   else if(z == "pgdn") g_scroll += g_visRows;
   else if(z == "ant" || z == "prox")
     {
      int n = ArraySize(g_ord);
      if(n > 0)
        {
         int p = 0; for(int i = 0; i < n; i++) if(g_ord[i] == g_cur) { p = i; break; }
         p = (p + (z == "prox" ? 1 : n - 1)) % n;
         g_cur = g_ord[p];
         CarregaSelecao();
        }
     }
   else if(z == "mapa0") g_mapa = 0;
   else if(z == "mapa1") g_mapa = 1;
   else if(StringFind(z, "cel:") == 0)
     {
      string p[]; StringSplit(z, ':', p);
      int d = (int)StringToInteger(p[1]), h = (int)StringToInteger(p[2]);
      g_sel[d] ^= (1 << h);
     }
   else if(StringFind(z, "dia:") == 0)
     {
      int d = Arg(z);
      g_sel[d] = (g_sel[d] == 0xFFFFFF) ? 0 : 0xFFFFFF;
     }
   else if(z == "melhores") SelecionaMelhores();
   else if(z == "limpar")   ArrayInitialize(g_sel, 0);
   else if(z == "criar")    CriaAlerta();
   else if(z == "chkjan")   { g_janela = !g_janela; SalvaRegras(); }
   else if(z == "chkpush")  { g_push = !g_push; SalvaRegras(); }
   else if(z == "chkfim")   { g_fim = !g_fim; SalvaRegras(); }
   else if(z == "antm")     { g_ant = MathMax(0, g_ant - 1); SalvaRegras(); }
   else if(z == "antp")     { g_ant = MathMin(60, g_ant + 1); SalvaRegras(); }
   else if(StringFind(z, "on:") == 0)  { int i = Arg(z); g_rg[i].on = !g_rg[i].on; SalvaRegras(); }
   else if(StringFind(z, "tst:") == 0) Dispara(Arg(z), 0, true, true);
   else if(StringFind(z, "edt:") == 0)
     {
      int a = AchaAtivo(g_rg[Arg(z)].sym);
      if(a >= 0) { g_cur = a; g_aba = 1; CarregaSelecao(); }
      else Mensagem("Ativo fora da lista analisada");
     }
   else if(StringFind(z, "del:") == 0)
     {
      int i = Arg(z), u = ArraySize(g_rg) - 1;
      for(int k = i; k < u; k++) g_rg[k] = g_rg[k + 1];
      ArrayResize(g_rg, u);
      SalvaRegras();
     }
   else if(z == "grip")          { g_modo = 2; g_mx0 = x; g_my0 = y; g_ow = g_w; g_oh = g_h; }
   else if(ly < AlturaBarra())   { g_modo = 1; g_mx0 = x; g_my0 = y; g_ox = g_x; g_oy = g_y; }
   Desenha();
  }

void MapaDaJanela()
  {
   CarregaSelecao();
   int t = 0; for(int d = 0; d < 7; d++) t |= g_sel[d];
   if(t != 0 || g_hsel == 0) return;
   int dm = MascaraDias(g_dia);
   for(int d = 0; d < 7; d++) if(((dm >> d) & 1) != 0) g_sel[d] = g_hsel;
  }

void Arrasta(int x, int y)
  {
   if(g_modo == 4)
     {
      if(!g_dragMov && MathAbs(x - g_mx0) + MathAbs(y - g_my0) < S(6)) return;
      if(g_dragMov && MathAbs(x - g_dragX) + MathAbs(y - g_dragY) < S(3)) return;
      g_dragMov = true; g_dragX = x; g_dragY = y;
      Desenha();
      return;
     }
   if(g_modo == 3)
     {
      int h = (x - g_x - g_rL) / MathMax(1, g_rCw);
      h = MathMax(0, MathMin(23, h));
      int a = MathMin(h, g_hIni), b = MathMax(h, g_hIni), m = 0;
      for(int k = a; k <= b; k++) m |= (1 << k);
      if(m != g_hsel) { g_hsel = m; Janela(); Desenha(); }
      return;
     }
   if(g_modo == 1)
     {
      g_x = g_ox + (x - g_mx0); g_y = g_oy + (y - g_my0);
      LimitaNaTela();
      ObjectSetInteger(0, g_obj, OBJPROP_XDISTANCE, g_x);
      ObjectSetInteger(0, g_obj, OBJPROP_YDISTANCE, g_y);
      ChartRedraw();
     }
   else if(g_modo == 2)
     {
      int w = MathMax(S(760), g_ow + (x - g_mx0)), h = MathMax(S(460), g_oh + (y - g_my0));
      if(w != g_w || h != g_h) { g_w = w; g_h = h; AplicaGeometria(); Desenha(); }
     }
  }

void Mouse(int x, int y, int estado)
  {
   bool dentro = Dentro(x, y);
   if(dentro && !g_sobre)
     { g_sobre = true; g_scrollChart = ChartGetInteger(0, CHART_MOUSE_SCROLL); ChartSetInteger(0, CHART_MOUSE_SCROLL, false); }
   else if(!dentro && g_sobre && g_modo == 0)
     { g_sobre = false; ChartSetInteger(0, CHART_MOUSE_SCROLL, g_scrollChart); }
   bool esq = (estado & 1) != 0, ant = (g_btnAnt & 1) != 0;
   g_btnAnt = estado;
   if(esq && !ant) { if(dentro) Clique(x - g_x, y - g_y, x, y, (estado & 8) != 0); }
   else if(esq && g_modo != 0) Arrasta(x, y);
   else if(!esq && g_modo != 0)
     {
      if(g_modo == 4) Solta(x, y);
      g_modo = 0; SalvaEstado();
      if(!dentro && g_sobre) { g_sobre = false; ChartSetInteger(0, CHART_MOUSE_SCROLL, g_scrollChart); }
     }
  }

//+------------------------------------------------------------------+
//| eventos                                                          |
//+------------------------------------------------------------------+
int OnInit()
  {
   g_esc = MathMax(0.6, InpFonte / 9.0);
   g_gv  = PFX + (string)ChartID() + "_";
   bool usaSalvo = GlobalVariableCheck(g_gv + "sig") && MathAbs(GV("sig", 0) - Assinatura()) < 1e-9;
   g_x = usaSalvo ? (int)GV("x", InpX) : InpX;
   g_y = usaSalvo ? (int)GV("y", InpY) : InpY;
   g_w = usaSalvo ? (int)GV("w", S(InpLargura)) : S(InpLargura);
   g_h = usaSalvo ? (int)GV("h", S(InpAltura)) : S(InpAltura);
   g_aba = MathMax(0, MathMin(3, (int)GV("aba", 0)));
   g_min = usaSalvo && GV("min", 0) != 0;
   LimitaNaTela();
   string cur = AccountInfoString(ACCOUNT_CURRENCY);
   g_moeda = (cur == "BRL") ? "R$" : (cur == "USD") ? "US$" : (cur == "EUR") ? "€" : cur;

   g_locOff = (int)MathRound((double)(TimeLocal() - TimeGMT()) / 1800.0) * 1800;
   IniBolsas();
   CarregaRegras();
   CarregaPins();
   MontaLista();
   Reanalisa();
   Agora();
   Atualiza();
   CarregaSelecao();

   ObjectDelete(0, g_obj);
   if(!cv.CreateBitmapLabel(0, 0, g_obj, g_x, g_y, g_w, g_min ? AlturaBarra() : g_h, COLOR_FORMAT_XRGB_NOALPHA))
      return INIT_FAILED;
   ObjectSetInteger(0, g_obj, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, g_obj, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, g_obj, OBJPROP_ZORDER, 1000);
   ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, true);
   ChartSetInteger(0, CHART_EVENT_MOUSE_WHEEL, true);
   Desenha();
   SalvaEstado();
   EventSetTimer(1);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_sobre) ChartSetInteger(0, CHART_MOUSE_SCROLL, g_scrollChart);
   SalvaEstado();
   SalvaRegras();
   cv.Destroy();
   ChartRedraw();
  }

void OnTick() {}

void OnTimer()
  {
   VerificaAlertas();
   bool redesenha = false;
   //--- análise progressiva: alguns ativos por segundo para não travar o terminal
   int n = ArraySize(g_at), feitos = 0;
   for(int k = 0; k < n && feitos < 8; k++)
     {
      int i = (g_rodizio + k) % n;
      if(g_at[i].ok || g_at[i].falhou) continue;
      if(Analisa(i)) redesenha = true;
      feitos++;
      g_rodizio = (i + 1) % n;
     }
   if(redesenha) Atualiza();
   if(!g_finalizado && n > 0 && Analisados() == n) { Finaliza(); redesenha = true; }
   if(TimeLocal() - g_ultAnalise >= 3600) { Reanalisa(); redesenha = true; }
   if(g_msg != "" && TimeLocal() > g_msgAte) { g_msg = ""; redesenha = true; }
   static datetime ultMin = 0;
   if(TimeLocal() / 60 != ultMin) { ultMin = TimeLocal() / 60; redesenha = true; }   // "próximo aviso"
   if(redesenha && g_modo == 0) Desenha();
  }

void OnTrade()
  {
   AnalisaHistorico();
   Atualiza();
   if(g_modo == 0) Desenha();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_MOUSE_MOVE)
      Mouse((int)lparam, (int)dparam, (int)StringToInteger(sparam));
   else if(id == CHARTEVENT_MOUSE_WHEEL)
     {
      int x = (int)(short)lparam, y = (int)(short)(lparam >> 16);
      if(Dentro(x, y) && g_aba != 1)
        {
         int novo = MathMax(0, MathMin(g_scroll + (dparam > 0 ? -3 : 3), g_nLin - g_visRows));
         if(novo != g_scroll) { g_scroll = novo; Desenha(); }
        }
     }
   else if(id == CHARTEVENT_CHART_CHANGE)
     {
      int ox = g_x, oy = g_y;
      LimitaNaTela();
      if(ox != g_x || oy != g_y) AplicaGeometria();
     }
  }
//+------------------------------------------------------------------+
