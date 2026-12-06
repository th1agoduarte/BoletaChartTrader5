//+------------------------------------------------------------------+
//|                                        RelatorioPerformance.mq5  |
//|  Relatório de performance da conta: Resumo, Operações, Gráficos  |
//|  Indicador (não opera): pode ficar no mesmo gráfico da boleta.   |
//+------------------------------------------------------------------+
#property copyright   "BoletaChartTrader5"
#property link        "https://github.com/th1agoduarte/BoletaChartTrader5"
#property version     "1.00"
#property description "Relatório de performance: resumo estatístico, lista de operações e gráficos (patrimônio, operações, ativos, período, horário)."
#property indicator_chart_window
#property indicator_plots 0

#include <Canvas\Canvas.mqh>

enum ENUM_PERIODO
  {
   PER_HOJE,      // Hoje
   PER_SEMANA,    // Semanal
   PER_30D,       // 30 Dias
   PER_MES,       // Mensal
   PER_3M,        // 3 Meses
   PER_TRIM,      // Trimestral
   PER_6M,        // 6 Meses
   PER_SEMESTRE,  // Semestre
   PER_ANO,       // Ano atual
   PER_12M,       // 12 Meses
   PER_TUDO,      // Tudo
   PER_PERSON     // Personalizado
  };

input group "Período"
input ENUM_PERIODO InpPeriodo = PER_HOJE;      // Período inicial
input datetime     InpDe      = D'2026.01.01'; // Personalizado: de
input datetime     InpAte     = 0;             // Personalizado: até (0 = agora)
input group "Janela"
input int          InpX       = 60;            // Posição X
input int          InpY       = 60;            // Posição Y
input int          InpLargura = 1040;          // Largura
input int          InpAltura  = 600;           // Altura
input int          InpFonte   = 9;             // Tamanho da fonte (escala a janela)

#define PFX     "BLR_"
#define NOME    "RelatorioPerformance"

#define C_FUNDO C'43,43,43'
#define C_BARRA C'30,30,30'
#define C_BORDA C'75,75,75'
#define C_CAIXA C'34,34,34'
#define C_ABA   C'70,70,70'
#define C_TXT   C'220,220,220'
#define C_DIM   C'165,165,165'
#define C_VERDE C'70,220,135'
#define C_VERM  C'240,90,90'
#define C_GRADE C'58,58,58'
#define C_ZEBRA C'48,48,48'
#define C_SEL   C'60,110,180'
#define C_BADGC C'35,105,65'
#define C_BADGV C'140,45,45'

//--- uma operação = de zerado a zerado (netting por ativo; hedge por posição)
struct Op
  {
   string   sym;
   datetime abre, fecha;
   int      lado;          // +1 começou comprado, -1 vendido
   double   volC, valC;    // volume comprado e Σ vol·preço
   double   volV, valV;    // volume vendido e Σ vol·preço
   double   qtdMax;        // maior posição aberta
   int      entradas;      // nº de execuções que aumentaram a posição
   double   bruto;         // DEAL_PROFIT
   double   com;           // DEAL_COMMISSION
   double   taxa;          // DEAL_FEE + DEAL_SWAP
   double   nocional;      // maior qtd·preço·valor do ponto
  };

struct Aberta { string chave; double liq; Op op; };

struct Stats
  {
   int    n, venc, perd, zer, seqV, seqP;
   double liq, bruto, lucroB, prejB, com, taxa;
   double medV, medP, maiorV, maiorP;
   double tV, tP, tTot;
   double maxQtd, patrNec, patrMax, dd, tempoMerc;
  };

CCanvas  cv;
string   g_obj = PFX + "canvas";
string   g_gv;
double   g_esc = 1;
int      g_x, g_y, g_w, g_h;
bool     g_min = false;
int      g_aba = 0, g_sub = 0, g_per = 0, g_drop = 0;
string   g_ativo = "";
string   g_moeda = "R$";
int      g_scroll = 0, g_sortCol = 2, g_sortDir = -1, g_visRows = 1;
string   g_msg = "";
datetime g_msgAte = 0;
int      g_nDeals = -1;
datetime g_de, g_ate;

Op       g_ops[];
int      g_vis[];          // índices de g_ops no filtro (ordem cronológica)
double   g_acum[];         // acumulado líquido por posição de g_vis
int      g_ord[];          // ordem de exibição da tabela (posições de g_vis)
string   g_ativos[];
Stats    st;

//--- mouse
int      g_btnAnt = 0, g_modo = 0;   // 1 mover, 2 redimensionar, 3 barra de rolagem
int      g_mx0, g_my0, g_ox, g_oy, g_ow, g_oh, g_sc0;
bool     g_sobre = false;
long     g_scrollChart = 1;

//--- zonas clicáveis (coordenadas do canvas)
struct Zona { int x, y, w, h; string id; };
Zona     g_z[];
int      g_rAtX, g_rAtY, g_rAtW, g_rPerX, g_rPerY, g_rPerW;
int      g_tabTop, g_tabBot, g_sbTop, g_sbH, g_thH;
int      g_c1, g_c1r, g_c2, g_c2r;

string   g_colNome[13] = {"Ativo","Abertura","Fechamento","Duração","Qtd","Preço Compra","Preço Venda","Médio",
                          "Res. Bruto","Res. (pts)","Custos","Res. Líquido","Acumulado"};
int      g_colW[13]    = {74, 98, 98, 66, 54, 80, 80, 44, 86, 80, 66, 86, 90};
string   g_subNome[5]  = {"Patrimônio","Operações","Ativos","Por Período","Por Horário"};

//+------------------------------------------------------------------+
//| utilidades                                                       |
//+------------------------------------------------------------------+
int    S(double v) { return (int)MathRound(v * g_esc); }
uint   A(color k)  { return ColorToARGB(k, 255); }
void   Fonte(double pt, bool negrito = false) { cv.FontSet("Segoe UI", -(int)MathRound(pt * g_esc * 10), negrito ? FW_BOLD : FW_NORMAL); }
void   T(int x, int y, string s, color k, uint al = 0) { cv.TextOut(x, y, s, A(k), al); }
int    TW(string s) { return cv.TextWidth(s); }
void   Ret(int x, int y, int w, int h, color k) { cv.FillRectangle(x, y, x + w - 1, y + h - 1, A(k)); }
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
string Pct(double v) { return Num(v, 2) + "%"; }
string Qtd(double v) { return Num(v, MathAbs(v - MathRound(v)) < 1e-9 ? 0 : 2); }

string Curto(double v)
  {
   double a = MathAbs(v);
   if(a >= 1e6) return Num(v / 1e6, 1) + "M";
   if(a >= 1e3) return Num(v / 1e3, 1) + "k";
   return Num(v, a < 10 && a != MathRound(a) ? 2 : 0);
  }

string Dur(double seg)
  {
   if(seg <= 0) return "-";
   long s = (long)MathRound(seg);
   long d = s / 86400, h = (s % 86400) / 3600, m = (s % 3600) / 60, x = s % 60;
   if(d > 0) return StringFormat("%dd%dh%dmin", (int)d, (int)h, (int)m);
   if(h > 0) return StringFormat("%dh%dmin%ds", (int)h, (int)m, (int)x);
   if(m > 0) return x > 0 ? StringFormat("%dmin%ds", (int)m, (int)x) : StringFormat("%dmin", (int)m);
   return StringFormat("%ds", (int)x);
  }

string DataHora(datetime t)
  {
   MqlDateTime s; TimeToStruct(t, s);
   return StringFormat("%02d/%02d/%02d %02d:%02d", s.day, s.mon, s.year % 100, s.hour, s.min);
  }
string Data(datetime t)
  {
   MqlDateTime s; TimeToStruct(t, s);
   return StringFormat("%02d/%02d/%04d", s.day, s.mon, s.year);
  }

string Corta(string s, int maxw)
  {
   if(TW(s) <= maxw) return s;
   while(StringLen(s) > 1 && TW(s + "...") > maxw) s = StringSubstr(s, 0, StringLen(s) - 1);
   return s + "...";
  }

double Passo(double faixa, int n)
  {
   if(faixa <= 0) return 1;
   double bruto = faixa / n;
   double mag = MathPow(10, MathFloor(MathLog10(bruto)));
   double f = bruto / mag;
   return (f < 1.5 ? 1 : f < 3 ? 2 : f < 7 ? 5 : 10) * mag;
  }

datetime Agora()
  {
   datetime t = TimeTradeServer();
   return t > 0 ? t : TimeCurrent();
  }

double Liq(const Op &o) { return o.bruto + o.com + o.taxa; }
int    Digitos(string sym) { return (int)SymbolInfoInteger(sym, SYMBOL_DIGITS); }
double Ponto(string sym)   { double p = SymbolInfoDouble(sym, SYMBOL_POINT); return p > 0 ? p : 1; }
double ValorPonto(string sym)
  {
   double tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE), ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
   return (tv > 0 && ts > 0) ? tv / ts : 0;
  }
double Pts(const Op &o)
  {
   if(o.volC <= 0 || o.volV <= 0) return 0;
   return (o.valV / o.volV - o.valC / o.volC) / Ponto(o.sym);
  }

//+------------------------------------------------------------------+
//| período                                                          |
//+------------------------------------------------------------------+
string NomePeriodo(int p)
  {
   switch(p)
     {
      case PER_HOJE:     return "Hoje";
      case PER_SEMANA:   return "Semanal";
      case PER_30D:      return "30 Dias";
      case PER_MES:      return "Mensal";
      case PER_3M:       return "3 Meses";
      case PER_TRIM:     return "Trimestral";
      case PER_6M:       return "6 Meses";
      case PER_SEMESTRE: return "Semestre";
      case PER_ANO:      { MqlDateTime s; TimeToStruct(Agora(), s); return (string)s.year; }
      case PER_12M:      return "12 Meses";
      case PER_TUDO:     return "Tudo";
     }
   return "Personalizado";
  }

void Intervalo(int p, datetime &de, datetime &ate)
  {
   datetime agora = Agora();
   MqlDateTime s; TimeToStruct(agora, s);
   datetime hoje = agora - (s.hour * 3600 + s.min * 60 + s.sec);
   MqlDateTime z = s; z.hour = 0; z.min = 0; z.sec = 0; z.day = 1;
   ate = agora + 60;
   switch(p)
     {
      case PER_HOJE:     de = hoje; break;
      case PER_SEMANA:   de = hoje - ((s.day_of_week + 6) % 7) * 86400; break;
      case PER_30D:      de = hoje - 29 * 86400; break;
      case PER_MES:      de = StructToTime(z); break;
      case PER_3M:       de = hoje - 89 * 86400; break;
      case PER_TRIM:     z.mon = ((s.mon - 1) / 3) * 3 + 1; de = StructToTime(z); break;
      case PER_6M:       de = hoje - 179 * 86400; break;
      case PER_SEMESTRE: z.mon = (s.mon <= 6) ? 1 : 7; de = StructToTime(z); break;
      case PER_ANO:      z.mon = 1; de = StructToTime(z); break;
      case PER_12M:      de = hoje - 364 * 86400; break;
      case PER_TUDO:     de = 0; break;
      default:           de = InpDe; ate = (InpAte > 0) ? InpAte : agora + 60; break;
     }
  }

//+------------------------------------------------------------------+
//| reconstrução das operações a partir dos negócios (deals)         |
//+------------------------------------------------------------------+
int AchaAberta(Aberta &ab[], string chave)
  {
   for(int i = 0; i < ArraySize(ab); i++) if(ab[i].chave == chave) return i;
   return -1;
  }

void Perna(Op &o, int d, double vol, double preco)
  {
   if(d > 0) { o.volC += vol; o.valC += vol * preco; }
   else      { o.volV += vol; o.valV += vol * preco; }
  }

void Reconstroi()
  {
   ArrayResize(g_ops, 0);
   Aberta ab[];
   if(!HistorySelect(0, Agora() + 86400)) return;
   int n = HistoryDealsTotal();
   g_nDeals = n;
   bool hedge = AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING;

   for(int i = 0; i < n; i++)
     {
      ulong t = HistoryDealGetTicket(i);
      if(t == 0) continue;
      long tipo = HistoryDealGetInteger(t, DEAL_TYPE);
      if(tipo != DEAL_TYPE_BUY && tipo != DEAL_TYPE_SELL) continue;
      string sym   = HistoryDealGetString(t, DEAL_SYMBOL);
      double vol   = HistoryDealGetDouble(t, DEAL_VOLUME);
      double preco = HistoryDealGetDouble(t, DEAL_PRICE);
      datetime tm  = (datetime)HistoryDealGetInteger(t, DEAL_TIME);
      double lucro = HistoryDealGetDouble(t, DEAL_PROFIT);
      double com   = HistoryDealGetDouble(t, DEAL_COMMISSION);
      double taxa  = HistoryDealGetDouble(t, DEAL_FEE) + HistoryDealGetDouble(t, DEAL_SWAP);
      if(vol <= 0) continue;
      int d = (tipo == DEAL_TYPE_BUY) ? 1 : -1;
      string chave = hedge ? (string)HistoryDealGetInteger(t, DEAL_POSITION_ID) : sym;
      int k = AchaAberta(ab, chave);
      double resto = vol;

      //--- parte que reduz/zera a posição existente (leva o lucro do negócio)
      if(k >= 0 && ab[k].liq * d < 0)
        {
         double fecha = MathMin(resto, MathAbs(ab[k].liq));
         Perna(ab[k].op, d, fecha, preco);
         ab[k].op.bruto += lucro;
         ab[k].op.com   += com * fecha / vol;
         ab[k].op.taxa  += taxa;
         ab[k].liq      += d * fecha;
         resto -= fecha;
         lucro = 0; taxa = 0;
         if(MathAbs(ab[k].liq) < 1e-9)
           {
            ab[k].op.fecha = tm;
            int m = ArraySize(g_ops); ArrayResize(g_ops, m + 1);
            g_ops[m] = ab[k].op;
            int u = ArraySize(ab) - 1;
            if(k != u) ab[k] = ab[u];
            ArrayResize(ab, u);
            k = -1;
           }
        }
      //--- parte que abre/aumenta
      if(resto > 1e-9)
        {
         if(k < 0)
           {
            k = ArraySize(ab); ArrayResize(ab, k + 1);
            ZeroMemory(ab[k].op);
            ab[k].chave = chave; ab[k].liq = 0;
            ab[k].op.sym = sym; ab[k].op.abre = tm; ab[k].op.lado = d;
           }
         Perna(ab[k].op, d, resto, preco);
         ab[k].op.entradas++;
         ab[k].op.bruto += lucro;
         ab[k].op.com   += com * resto / vol;
         ab[k].op.taxa  += taxa;
         ab[k].liq      += d * resto;
         double q = MathAbs(ab[k].liq);
         ab[k].op.qtdMax   = MathMax(ab[k].op.qtdMax, q);
         ab[k].op.nocional = MathMax(ab[k].op.nocional, q * preco * ValorPonto(sym));
        }
     }

   //--- lista de ativos com operações
   ArrayResize(g_ativos, 0);
   for(int i = 0; i < ArraySize(g_ops); i++)
     {
      bool tem = false;
      for(int j = 0; j < ArraySize(g_ativos); j++) if(g_ativos[j] == g_ops[i].sym) { tem = true; break; }
      if(!tem) { int m = ArraySize(g_ativos); ArrayResize(g_ativos, m + 1); g_ativos[m] = g_ops[i].sym; }
     }
  }

//+------------------------------------------------------------------+
//| filtro + estatísticas                                            |
//+------------------------------------------------------------------+
void Calcula()
  {
   Intervalo(g_per, g_de, g_ate);
   ArrayResize(g_vis, 0);
   for(int i = 0; i < ArraySize(g_ops); i++)
      if(g_ops[i].fecha >= g_de && g_ops[i].fecha < g_ate && (g_ativo == "" || g_ops[i].sym == g_ativo))
        { int m = ArraySize(g_vis); ArrayResize(g_vis, m + 1); g_vis[m] = i; }

   ZeroMemory(st);
   int n = ArraySize(g_vis);
   ArrayResize(g_acum, n);
   double cum = 0, pico = 0;
   int sv = 0, sp = 0;
   double ini[], fim[];
   ArrayResize(ini, n); ArrayResize(fim, n);
   for(int j = 0; j < n; j++)
     {
      Op o = g_ops[g_vis[j]];
      double br = o.bruto, lq = Liq(o), dur = (double)(o.fecha - o.abre);
      st.n++;
      st.bruto += br; st.com += o.com; st.taxa += o.taxa;
      st.tTot += dur;
      if(br > 0.004)
        { st.venc++; st.lucroB += br; st.tV += dur; st.maiorV = MathMax(st.maiorV, br); sv++; sp = 0; }
      else if(br < -0.004)
        { st.perd++; st.prejB += br; st.tP += dur; st.maiorP = MathMin(st.maiorP, br); sp++; sv = 0; }
      else
        { st.zer++; sv = 0; sp = 0; }
      st.seqV = MathMax(st.seqV, sv);
      st.seqP = MathMax(st.seqP, sp);
      cum += lq;
      g_acum[j] = cum;
      pico = MathMax(pico, cum);
      st.patrMax = MathMax(st.patrMax, cum);
      st.dd = MathMin(st.dd, cum - pico);
      st.maxQtd  = MathMax(st.maxQtd, o.qtdMax);
      st.patrNec = MathMax(st.patrNec, o.nocional);
      ini[j] = (double)o.abre; fim[j] = (double)o.fecha;
     }
   st.liq  = st.bruto + st.com + st.taxa;
   st.medV = st.venc > 0 ? st.lucroB / st.venc : 0;
   st.medP = st.perd > 0 ? st.prejB / st.perd : 0;

   //--- % do tempo posicionado (união dos intervalos)
   if(n > 0)
     {
      double iv[][2];
      ArrayResize(iv, n);
      for(int j = 0; j < n; j++) { iv[j][0] = ini[j]; iv[j][1] = fim[j]; }
      ArraySort(iv);
      double tot = 0, a = iv[0][0], b = iv[0][1];
      for(int j = 1; j < n; j++)
        {
         if(iv[j][0] <= b) b = MathMax(b, iv[j][1]);
         else { tot += b - a; a = iv[j][0]; b = iv[j][1]; }
        }
      tot += b - a;
      double t0 = MathMax((double)g_de, iv[0][0]);
      double t1 = MathMin((double)g_ate, (double)Agora());
      if(t1 > t0) st.tempoMerc = MathMin(100.0, 100.0 * tot / (t1 - t0));
     }
   Ordena();
  }

double ChaveTexto(string s)
  {
   double k = 0, f = 1;
   for(int i = 0; i < 7 && i < StringLen(s); i++) { f /= 128.0; k += (StringGetCharacter(s, i) % 128) * f; }
   return k;
  }

double Chave(int j)
  {
   Op o = g_ops[g_vis[j]];
   switch(g_sortCol)
     {
      case 0:  return ChaveTexto(o.sym);
      case 1:  return (double)o.abre;
      case 2:  return (double)o.fecha;
      case 3:  return (double)(o.fecha - o.abre);
      case 4:  return o.lado > 0 ? o.volC : o.volV;
      case 5:  return o.volC > 0 ? o.valC / o.volC : 0;
      case 6:  return o.volV > 0 ? o.valV / o.volV : 0;
      case 7:  return o.entradas > 1 ? 1 : 0;
      case 8:  return o.bruto;
      case 9:  return Pts(o);
      case 10: return o.com + o.taxa;
      case 11: return Liq(o);
     }
   return (double)j;
  }

void Ordena()
  {
   int n = ArraySize(g_vis);
   ArrayResize(g_ord, n);
   if(n == 0) return;
   double k[][2];
   ArrayResize(k, n);
   for(int j = 0; j < n; j++) { k[j][0] = Chave(j); k[j][1] = j; }
   ArraySort(k);
   for(int m = 0; m < n; m++) g_ord[m] = (int)k[g_sortDir > 0 ? m : n - 1 - m][1];
  }

//+------------------------------------------------------------------+
//| desenho                                                          |
//+------------------------------------------------------------------+
int AlturaBarra() { return S(30); }

void Triangulo(int x, int y, bool baixo, color k)
  {
   if(baixo) cv.FillTriangle(x, y, x + S(8), y, x + S(4), y + S(4), A(k));
   else      cv.FillTriangle(x, y + S(4), x + S(8), y + S(4), x + S(4), y, A(k));
  }

void Desenha()
  {
   ArrayResize(g_z, 0);
   cv.Erase(A(C_FUNDO));
   DesenhaBarra();
   if(!g_min)
     {
      DesenhaFiltros();
      DesenhaFaixa();
      int top = S(98);
      if(g_aba == 0)      DesenhaResumo(top);
      else if(g_aba == 1) DesenhaTabela(top);
      else                DesenhaGraficos(top);
      //--- alça de redimensionar
      for(int i = 0; i < 3; i++)
         cv.Line(g_w - S(4 + 4 * i), g_h - S(3), g_w - S(3), g_h - S(4 + 4 * i), A(C_DIM));
      Z(g_w - S(14), g_h - S(14), S(14), S(14), "grip");
      if(g_drop == 1) DesenhaLista(g_rAtX, g_rAtY, g_rAtW, true);
      if(g_drop == 2) DesenhaLista(g_rPerX, g_rPerY, g_rPerW, false);
     }
   Borda(0, 0, g_w, g_h, C_BORDA);
   cv.Update(true);
  }

void DesenhaBarra()
  {
   int hb = AlturaBarra();
   Ret(0, 0, g_w, hb, C_BARRA);
   Fonte(9.5);
   string abas[3] = {"Resumo", "Operações", "Gráficos"};
   int x = S(10);
   for(int i = 0; i < 3; i++)
     {
      int w = S(96);
      if(i == g_aba && !g_min) Ret(x, S(4), w, hb - S(8), C_ABA);
      T(x + w / 2, hb / 2, abas[i], (i == g_aba && !g_min) ? C_TXT : C_DIM, TA_CENTER | TA_VCENTER);
      Z(x, S(4), w, hb - S(8), "aba" + (string)i);
      x += w + S(4);
     }
   //--- botões à direita: CSV, minimizar, fechar
   int bw = S(26), y0 = S(4), bh = hb - S(8);
   int xf = g_w - S(6) - bw;
   cv.Line(xf + S(8), y0 + S(6), xf + bw - S(9), y0 + bh - S(7), A(C_TXT));
   cv.Line(xf + bw - S(9), y0 + S(6), xf + S(8), y0 + bh - S(7), A(C_TXT));
   Z(xf, y0, bw, bh, "fechar");
   int xm = xf - bw - S(2);
   if(g_min) Borda(xm + S(8), y0 + S(6), bw - S(16), bh - S(12), C_TXT);
   else      cv.LineHorizontal(xm + S(8), xm + bw - S(8), y0 + bh - S(7), A(C_TXT));
   Z(xm, y0, bw, bh, "min");
   Fonte(8);
   int wc = TW("CSV") + S(12);
   int xc = xm - wc - S(6);
   Borda(xc, y0 + S(3), wc, bh - S(6), C_DIM);
   T(xc + wc / 2, hb / 2, "CSV", C_TXT, TA_CENTER | TA_VCENTER);
   Z(xc, y0, wc, bh, "csv");
   if(g_msg != "")
     {
      Fonte(8.5);
      T(xc - S(10), hb / 2, Corta(g_msg, xc - x - S(20)), C_VERDE, TA_RIGHT | TA_VCENTER);
     }
   else if(g_min)
     {
      Fonte(8.5);
      T(xc - S(10), hb / 2, "Resultado: " + Din(st.liq), CorS(st.liq), TA_RIGHT | TA_VCENTER);
     }
  }

void Caixa(int x, int y, int w, int h, string txt, bool seta, color k = C_TXT)
  {
   Ret(x, y, w, h, C_CAIXA);
   Borda(x, y, w, h, C_BORDA);
   int fim = seta ? w - S(22) : w - S(10);
   T(x + S(8), y + h / 2, Corta(txt, fim - S(4)), k, TA_LEFT | TA_VCENTER);
   if(seta) Triangulo(x + w - S(16), y + h / 2 - S(2), true, C_DIM);
  }

void DesenhaFiltros()
  {
   int y = S(36), h = S(24);
   Fonte(9);
   string conta = StringFormat("%s  %I64d - %s", AccountInfoString(ACCOUNT_COMPANY),
                               AccountInfoInteger(ACCOUNT_LOGIN), AccountInfoString(ACCOUNT_NAME));
   int x = S(8), wConta = S(300);
   Caixa(x, y, wConta, h, conta, false);
   x += wConta + S(8);
   g_rAtX = x; g_rAtY = y + h; g_rAtW = S(150);
   Caixa(x, y, g_rAtW, h, g_ativo == "" ? "Todos Ativos" : g_ativo, true);
   Z(x, y, g_rAtW, h, "dropat");
   x += g_rAtW + S(8);
   g_rPerX = x; g_rPerY = y + h; g_rPerW = S(150);
   Caixa(x, y, g_rPerW, h, NomePeriodo(g_per), true);
   Z(x, y, g_rPerW, h, "dropper");
   x += g_rPerW + S(10);
   datetime ate = MathMin(g_ate, Agora());
   string faixa = (g_per == PER_TUDO) ? "todo o histórico" : Data(g_de) + "  a  " + Data(ate);
   T(x, y + h / 2, faixa, C_DIM, TA_LEFT | TA_VCENTER);
  }

void DesenhaFaixa()
  {
   int y = S(66), h = S(24);
   Fonte(8.5);
   string lab[7] = {"Resultado Total", "Lucro Bruto", "Prejuízo Bruto", "Operações", "Vencedoras", "Custos", "Comissões"};
   string val[7];
   color  cor[7];
   val[0] = Din(st.liq);       cor[0] = CorS(st.liq);
   val[1] = Din(st.lucroB);    cor[1] = C_VERDE;
   val[2] = Din(st.prejB);     cor[2] = C_VERM;
   val[3] = (string)st.n;      cor[3] = C_TXT;
   val[4] = Pct(st.n > 0 ? 100.0 * st.venc / st.n : 0); cor[4] = C_TXT;
   val[5] = Din(st.taxa);      cor[5] = st.taxa < 0 ? C_VERM : C_TXT;
   val[6] = Din(st.com);       cor[6] = st.com < 0 ? C_VERM : C_TXT;
   int x = S(8);
   for(int i = 0; i < 7; i++)
     {
      int bw = TW(lab[i]) + TW(val[i]) + S(22);
      if(x + bw > g_w - S(8)) break;
      Ret(x, y, bw, h, C_CAIXA);
      T(x + S(8), y + h / 2, lab[i], C_DIM, TA_LEFT | TA_VCENTER);
      T(x + bw - S(8), y + h / 2, val[i], cor[i], TA_RIGHT | TA_VCENTER);
      x += bw + S(4);
     }
  }

void DesenhaLista(int x, int y, int w, bool ativos)
  {
   Fonte(9);
   int ih = S(22);
   string itens[];
   if(ativos)
     {
      ArrayResize(itens, ArraySize(g_ativos) + 1);
      itens[0] = "Todos Ativos";
      for(int i = 0; i < ArraySize(g_ativos); i++) itens[i + 1] = g_ativos[i];
     }
   else
     {
      ArrayResize(itens, PER_PERSON + 1);
      for(int i = 0; i <= PER_PERSON; i++) itens[i] = NomePeriodo(i);
     }
   int n = ArraySize(itens);
   int caber = MathMax(1, (g_h - y - S(6)) / ih);
   if(n > caber) n = caber;
   Ret(x, y, w, n * ih + S(4), C_BARRA);
   Borda(x, y, w, n * ih + S(4), C_BORDA);
   for(int i = 0; i < n; i++)
     {
      int yy = y + S(2) + i * ih;
      bool sel = ativos ? ((i == 0 && g_ativo == "") || (i > 0 && itens[i] == g_ativo)) : (i == g_per);
      if(sel) Ret(x + S(2), yy, w - S(4), ih, C_SEL);
      string txt = itens[i];
      if(!ativos && i == PER_PERSON) txt += "  (" + Data(InpDe) + ")";
      T(x + S(10), yy + ih / 2, Corta(txt, w - S(16)), C_TXT, TA_LEFT | TA_VCENTER);
      Z(x, yy, w, ih, (ativos ? "at:" : "per:") + (string)i);
     }
  }

//--- Resumo ---------------------------------------------------------
void Par(int y, string l1, string v1, color k1, string l2 = "", string v2 = "", color k2 = C_TXT)
  {
   T(g_c1, y, l1, C_DIM);
   T(g_c1r, y, v1, k1, TA_RIGHT);
   if(l2 != "") { T(g_c2, y, l2, C_DIM); T(g_c2r, y, v2, k2, TA_RIGHT); }
  }

void DesenhaResumo(int top)
  {
   g_c1 = S(24); g_c1r = g_w / 2 - S(24); g_c2 = g_w / 2 + S(16); g_c2r = g_w - S(24);
   int rh = S(19), gap = S(13), y = top + S(10);
   Fonte(9);
   double fator = st.prejB < 0 ? st.lucroB / -st.prejB : 0;
   double razao = st.medP < 0 ? st.medV / -st.medP : 0;
   string pctV = Pct(st.n > 0 ? 100.0 * st.venc / st.n : 0);

   Par(y, "Saldo Líquido Total", Din(st.liq), CorS(st.liq), "Saldo Total (bruto)", Din(st.bruto), CorS(st.bruto)); y += rh;
   Par(y, "Lucro Bruto", Din(st.lucroB), C_VERDE, "Prejuízo Bruto", Din(st.prejB), C_VERM); y += rh;
   Par(y, "Fator de Lucro", Num(fator, 2), C_TXT, "Custos (comissões + taxas)", Din(st.com + st.taxa), st.com + st.taxa < 0 ? C_VERM : C_TXT); y += rh + gap;

   Par(y, "Número Total de Operações", (string)st.n, C_TXT, "Percentual de Operações Vencedoras", pctV, C_TXT); y += rh;
   Par(y, "Operações Vencedoras", (string)st.venc, C_TXT, "Operações Perdedoras", (string)st.perd, C_TXT); y += rh;
   Par(y, "Operações Zeradas", (string)st.zer, C_TXT); y += rh + gap;

   Par(y, "Média de Lucro/Prejuízo", Din(st.n > 0 ? st.liq / st.n : 0), CorS(st.liq), "Razão Média Lucro:Média Prejuízo", Num(razao, 2), C_TXT); y += rh;
   Par(y, "Média de Operações Vencedoras", Din(st.medV), C_VERDE, "Média de Operações Perdedoras", Din(st.medP), C_VERM); y += rh;
   Par(y, "Maior Operação Vencedora", Din(st.maiorV), C_VERDE, "Maior Operação Perdedora", Din(st.maiorP), C_VERM); y += rh;
   Par(y, "Maior Sequência Vencedora", (string)st.seqV, C_TXT, "Maior Sequência Perdedora", (string)st.seqP, C_TXT); y += rh;
   Par(y, "Média de Tempo em Op. Vencedoras", Dur(st.venc > 0 ? st.tV / st.venc : 0), C_TXT,
       "Média de Tempo em Op. Perdedoras", Dur(st.perd > 0 ? st.tP / st.perd : 0), C_TXT); y += rh;
   Par(y, "Tempo Médio de Operação Total", Dur(st.n > 0 ? st.tTot / st.n : 0), C_TXT, "Tempo Total em Operação", Dur(st.tTot), C_TXT); y += rh + gap;

   Par(y, "Máximo Ações/Contratos", Qtd(st.maxQtd), C_TXT, "Patrimônio Necessário (Maior Operação)", Din(st.patrNec), C_TXT); y += rh;
   Par(y, "Retorno no Capital Inicial", Pct(st.patrNec > 0 ? 100.0 * st.liq / st.patrNec : 0), CorS(st.liq),
       "Percentual de Tempo no Mercado", st.n > 0 ? Pct(st.tempoMerc) : "-", C_TXT); y += rh;
   Par(y, "Patrimônio Máximo", Din(st.patrMax), CorS(st.patrMax)); y += rh + gap;

   Fonte(9, true);
   T(g_c1, y, "Declínio Máximo (Topo ao Fundo)", C_TXT);
   T(g_c2, y, "Declínio Máximo (Trade a Trade)", C_TXT);
   y += rh;
   Fonte(9);
   Par(y, "Valor", Din(st.dd), C_VERM, "Valor", Din(st.maiorP), C_VERM); y += rh;
   string p1 = st.liq > 0 ? Pct(100.0 * -st.dd / st.liq) : "-";
   string p2 = st.liq > 0 ? Pct(100.0 * -st.maiorP / st.liq) : "-";
   Par(y, "Drawdown como % do Saldo Total", p1, C_TXT, "Drawdown como % do Saldo Total", p2, C_TXT);
  }

//--- Operações (tabela) ----------------------------------------------
void Celula(int x, int w, int y, string s, color k, int al)
  {
   int pad = S(6);
   s = Corta(s, w - 2 * pad);
   if(al == 0)      T(x + pad, y, s, k, TA_LEFT | TA_VCENTER);
   else if(al == 1) T(x + w / 2, y, s, k, TA_CENTER | TA_VCENTER);
   else             T(x + w - pad, y, s, k, TA_RIGHT | TA_VCENTER);
  }

void DesenhaTabela(int top)
  {
   int hh = S(22), rh = S(19), sbw = S(12);
   int x0 = S(6), bottom = g_h - S(8);
   Fonte(8.5);
   //--- cabeçalho
   Ret(x0, top, g_w - 2 * x0, hh, C_BARRA);
   int x = x0;
   for(int k = 0; k < 13; k++)
     {
      int w = S(g_colW[k]);
      if(x >= g_w - sbw - x0) break;
      Celula(x, w, top + hh / 2, g_colNome[k], g_sortCol == k ? C_TXT : C_DIM, k == 0 ? 0 : (k == 4 || k == 7) ? 1 : 2);
      if(g_sortCol == k) Triangulo(x + S(2), top + hh / 2 - S(2), g_sortDir < 0, C_TXT);
      Z(x, top, w, hh, "col:" + (string)k);
      x += w;
     }
   int y0 = top + hh;
   int n = ArraySize(g_ord);
   g_visRows = MathMax(1, (bottom - y0) / rh);
   g_scroll = MathMax(0, MathMin(g_scroll, n - g_visRows));
   g_tabTop = y0; g_tabBot = bottom;
   if(n == 0)
     {
      Fonte(9.5);
      T(g_w / 2, (y0 + bottom) / 2, "Nenhuma operação encerrada no período", C_DIM, TA_CENTER | TA_VCENTER);
      return;
     }
   for(int r = 0; r < g_visRows && g_scroll + r < n; r++)
     {
      int j = g_ord[g_scroll + r];
      Op o = g_ops[g_vis[j]];
      int y = y0 + r * rh, yc = y + rh / 2;
      if(r % 2 == 1) Ret(x0, y, g_w - 2 * x0 - sbw, rh, C_ZEBRA);
      int dg = Digitos(o.sym);
      double q = o.lado > 0 ? o.volC : o.volV, lq = Liq(o), pts = Pts(o);
      x = x0;
      for(int k = 0; k < 13; k++)
        {
         int w = S(g_colW[k]);
         if(x >= g_w - sbw - x0) break;
         switch(k)
           {
            case 0:  Celula(x, w, yc, o.sym, C_TXT, 0); break;
            case 1:  Celula(x, w, yc, DataHora(o.abre), C_TXT, 0); break;
            case 2:  Celula(x, w, yc, DataHora(o.fecha), C_TXT, 0); break;
            case 3:  Celula(x, w, yc, Dur((double)(o.fecha - o.abre)), C_TXT, 2); break;
            case 4:
              {
               string s = Qtd(q) + (o.lado > 0 ? " C" : " V");
               int bw = MathMin(w - S(8), TW(s) + S(10));
               Ret(x + (w - bw) / 2, y + S(2), bw, rh - S(4), o.lado > 0 ? C_BADGC : C_BADGV);
               Celula(x, w, yc, s, C_TXT, 1);
               break;
              }
            case 5:  Celula(x, w, yc, o.volC > 0 ? Num(o.valC / o.volC, dg) : "-", C_TXT, 2); break;
            case 6:  Celula(x, w, yc, o.volV > 0 ? Num(o.valV / o.volV, dg) : "-", C_TXT, 2); break;
            case 7:  Celula(x, w, yc, o.entradas > 1 ? "Sim" : "Não", C_TXT, 1); break;
            case 8:  Celula(x, w, yc, Din(o.bruto), CorS(o.bruto), 2); break;
            case 9:  Celula(x, w, yc, Num(pts, 2) + " pts", CorS(pts), 2); break;
            case 10: Celula(x, w, yc, Din(o.com + o.taxa), o.com + o.taxa < 0 ? C_VERM : C_TXT, 2); break;
            case 11: Celula(x, w, yc, Din(lq), CorS(lq), 2); break;
            case 12: Celula(x, w, yc, Din(g_acum[j]), CorS(g_acum[j]), 2); break;
           }
         x += w;
        }
     }
   //--- barra de rolagem
   if(n > g_visRows)
     {
      int sx = g_w - x0 - sbw, track = bottom - y0;
      Ret(sx, y0, sbw, track, C_CAIXA);
      g_thH = MathMax(S(24), track * g_visRows / n);
      int maxSc = n - g_visRows;
      int ty = y0 + (int)((double)(track - g_thH) * g_scroll / maxSc);
      Ret(sx + S(2), ty, sbw - S(4), g_thH, C_ABA);
      g_sbTop = y0; g_sbH = track;
      Z(sx, y0, sbw, ty - y0, "pgup");
      Z(sx, ty + g_thH, sbw, bottom - ty - g_thH, "pgdn");
      Z(sx, ty, sbw, g_thH, "thumb");
     }
  }

//--- Gráficos --------------------------------------------------------
double g_vmin, g_vmax;
int    g_gT, g_gB;
int    YV(double v) { return (int)MathRound(g_gB - (v - g_vmin) / (g_vmax - g_vmin) * (g_gB - g_gT)); }

void Escala(double mn, double mx)
  {
   mn = MathMin(0, mn); mx = MathMax(0, mx);
   if(mx - mn < 1e-9) { mx += 1; mn -= 1; }
   double pad = (mx - mn) * 0.08;
   g_vmin = mn - pad; g_vmax = mx + pad;
  }

void EixoY(int L, int R)
  {
   Fonte(8);
   double st_ = Passo(g_vmax - g_vmin, 6);
   for(double v = MathCeil(g_vmin / st_) * st_; v <= g_vmax + 1e-9; v += st_)
     {
      int y = YV(v);
      cv.LineHorizontal(L, R, y, A(C_GRADE));
      T(R + S(6), y, Curto(v), C_DIM, TA_LEFT | TA_VCENTER);
     }
   cv.LineHorizontal(L, R, YV(0), A(C_DIM));
  }

void Vazio(int L, int T_, int R, int B)
  {
   Fonte(9.5);
   T((L + R) / 2, (T_ + B) / 2, "Nenhuma operação encerrada no período", C_DIM, TA_CENTER | TA_VCENTER);
  }

void BarrasV(string &rot[], double &v[], int L, int T_, int R, int B, bool rotTodos)
  {
   int n = ArraySize(v);
   if(n == 0) { Vazio(L, T_, R, B); return; }
   double mn = 0, mx = 0;
   for(int i = 0; i < n; i++) { mn = MathMin(mn, v[i]); mx = MathMax(mx, v[i]); }
   g_gT = T_; g_gB = B;
   Escala(mn, mx);
   EixoY(L, R);
   double w = (double)(R - L) / n;
   int gap = w > S(6) ? (int)MathMax(1, w * 0.18) : 0;
   int y0 = YV(0);
   Fonte(8);
   int passo = (int)MathMax(1, MathCeil((TW("00/00/0000") + S(10)) / MathMax(w, 1)));
   for(int i = 0; i < n; i++)
     {
      int x1 = L + (int)(i * w) + gap / 2, x2 = L + (int)((i + 1) * w) - gap / 2 - 1;
      if(x2 < x1) x2 = x1;
      int yv = YV(v[i]);
      cv.FillRectangle(x1, MathMin(y0, yv), x2, MathMax(y0, yv), A(v[i] >= 0 ? C_VERDE : C_VERM));
      if(rot[i] != "" && (rotTodos || i % passo == 0))
         T((x1 + x2) / 2, B + S(6), rot[i], C_DIM, TA_CENTER | TA_TOP);
     }
  }

void GrafPatrimonio(int L, int T_, int R, int B)
  {
   int n = ArraySize(g_vis);
   if(n == 0) { Vazio(L, T_, R, B); return; }
   datetime t0 = (g_de > 0) ? g_de : g_ops[g_vis[0]].abre;
   t0 = (datetime)MathMin(t0, g_ops[g_vis[0]].fecha);
   datetime t1 = (datetime)MathMax(MathMin(g_ate, Agora()), g_ops[g_vis[n - 1]].fecha);
   if(t1 <= t0) t1 = t0 + 60;
   double mn = 0, mx = 0;
   for(int j = 0; j < n; j++) { mn = MathMin(mn, g_acum[j]); mx = MathMax(mx, g_acum[j]); }
   g_gT = T_; g_gB = B;
   Escala(mn, mx);
   EixoY(L, R);
   int px[]; double pv[];
   ArrayResize(px, n + 1); ArrayResize(pv, n + 1);
   px[0] = L; pv[0] = 0;
   for(int j = 0; j < n; j++)
     {
      px[j + 1] = L + (int)((double)(g_ops[g_vis[j]].fecha - t0) / (t1 - t0) * (R - L));
      pv[j + 1] = g_acum[j];
     }
   int y0 = YV(0);
   for(int i = 0; i < n; i++)
     {
      int xa = px[i], xb = px[i + 1];
      for(int xx = xa; xx <= xb; xx++)
        {
         double v = (xb == xa) ? pv[i + 1] : pv[i] + (pv[i + 1] - pv[i]) * (xx - xa) / (double)(xb - xa);
         int yv = YV(v);
         if(yv != y0) cv.LineVertical(xx, MathMin(y0, yv), MathMax(y0, yv), A(v >= 0 ? C_VERDE : C_VERM));
        }
     }
   cv.LineHorizontal(L, R, y0, A(C_TXT));
   //--- datas no eixo X
   Fonte(8);
   bool curto = (t1 - t0) < 2 * 86400;
   for(int k = 0; k <= 6; k++)
     {
      datetime t = t0 + (datetime)((t1 - t0) * k / 6);
      int x = L + (R - L) * k / 6;
      string s = curto ? TimeToString(t, TIME_MINUTES) : Data(t);
      T(x, B + S(6), s, C_DIM, k == 0 ? TA_LEFT : k == 6 ? TA_RIGHT : TA_CENTER);
     }
  }

void GrafOperacoes(int L, int T_, int R, int B)
  {
   int n = ArraySize(g_vis);
   string rot[]; double v[];
   ArrayResize(rot, n); ArrayResize(v, n);
   for(int j = 0; j < n; j++) { v[j] = Liq(g_ops[g_vis[j]]); rot[j] = (string)(j + 1); }
   BarrasV(rot, v, L, T_, R, B, false);
  }

void GrafPeriodo(int L, int T_, int R, int B)
  {
   int n = ArraySize(g_vis);
   string rot[]; double v[];
   if(n > 0)
     {
      datetime ini = g_ops[g_vis[0]].fecha, fim = g_ops[g_vis[n - 1]].fecha;
      bool mensal = (fim - ini) > 62 * 86400;
      string ult = "";
      for(int j = 0; j < n; j++)
        {
         MqlDateTime s; TimeToStruct(g_ops[g_vis[j]].fecha, s);
         string ch = mensal ? StringFormat("%02d/%04d", s.mon, s.year) : StringFormat("%02d/%02d", s.day, s.mon);
         int m = ArraySize(v);
         if(ch != ult) { ArrayResize(v, m + 1); ArrayResize(rot, m + 1); v[m] = 0; rot[m] = ch; ult = ch; m++; }
         v[m - 1] += Liq(g_ops[g_vis[j]]);
        }
     }
   BarrasV(rot, v, L, T_, R, B, false);
  }

void GrafHorario(int L, int T_, int R, int B)
  {
   int n = ArraySize(g_vis);
   string rot[]; double v[];
   if(n > 0)
     {
      double hv[24]; ArrayInitialize(hv, 0);
      int hmin = 23, hmax = 0;
      for(int j = 0; j < n; j++)
        {
         MqlDateTime s; TimeToStruct(g_ops[g_vis[j]].abre, s);
         hv[s.hour] += Liq(g_ops[g_vis[j]]);
         hmin = MathMin(hmin, s.hour); hmax = MathMax(hmax, s.hour);
        }
      for(int h = hmin; h <= hmax; h++)
        {
         int m = ArraySize(v); ArrayResize(v, m + 1); ArrayResize(rot, m + 1);
         v[m] = hv[h]; rot[m] = StringFormat("%02dh", h);
        }
     }
   BarrasV(rot, v, L, T_, R, B, true);
  }

void GrafAtivos(int L, int T_, int R, int B)
  {
   int n = ArraySize(g_vis);
   if(n == 0) { Vazio(L, T_, R, B); return; }
   string sym[]; double v[]; int cnt[];
   for(int j = 0; j < n; j++)
     {
      Op o = g_ops[g_vis[j]];
      int k = -1;
      for(int i = 0; i < ArraySize(sym); i++) if(sym[i] == o.sym) { k = i; break; }
      if(k < 0) { k = ArraySize(sym); ArrayResize(sym, k + 1); ArrayResize(v, k + 1); ArrayResize(cnt, k + 1); sym[k] = o.sym; v[k] = 0; cnt[k] = 0; }
      v[k] += Liq(o); cnt[k]++;
     }
   int m = ArraySize(sym);
   for(int a = 0; a < m - 1; a++)
      for(int b = a + 1; b < m; b++)
         if(v[b] > v[a])
           {
            double tv = v[a]; v[a] = v[b]; v[b] = tv;
            string ts = sym[a]; sym[a] = sym[b]; sym[b] = ts;
            int tc = cnt[a]; cnt[a] = cnt[b]; cnt[b] = tc;
           }
   double mn = 0, mx = 0;
   for(int i = 0; i < m; i++) { mn = MathMin(mn, v[i]); mx = MathMax(mx, v[i]); }
   if(mx - mn < 1e-9) mx = mn + 1;
   int lx = L + S(90), rx = R - S(150);
   int rh = (int)MathMin(S(28), (double)(B - T_) / m);
   int x0 = lx + (int)((0 - mn) / (mx - mn) * (rx - lx));
   Fonte(9);
   for(int i = 0; i < m && rh >= S(10); i++)
     {
      int y = T_ + i * rh, yc = y + rh / 2;
      int xv = lx + (int)((v[i] - mn) / (mx - mn) * (rx - lx));
      T(lx - S(10), yc, sym[i], C_TXT, TA_RIGHT | TA_VCENTER);
      cv.FillRectangle(MathMin(x0, xv), y + S(3), MathMax(x0, xv), y + rh - S(4), A(v[i] >= 0 ? C_VERDE : C_VERM));
      T(MathMax(x0, xv) + S(8), yc, Din(v[i]) + "  (" + (string)cnt[i] + " op.)", CorS(v[i]), TA_LEFT | TA_VCENTER);
     }
   cv.LineVertical(x0, T_, T_ + m * rh, A(C_DIM));
  }

void DesenhaGraficos(int top)
  {
   int sh = S(26);
   int ys = g_h - sh - S(4);
   //--- sub-abas
   Fonte(9);
   int x = S(6);
   Ret(S(2), ys, g_w - S(4), sh, C_BARRA);
   for(int i = 0; i < 5; i++)
     {
      int w = S(120);
      if(i == g_sub) Ret(x, ys + S(2), w, sh - S(4), C_ABA);
      T(x + w / 2, ys + sh / 2, g_subNome[i], i == g_sub ? C_TXT : C_DIM, TA_CENTER | TA_VCENTER);
      Z(x, ys, w, sh, "sub" + (string)i);
      x += w + S(4);
     }
   string tit[5] = {"Patrimônio (resultado líquido acumulado)", "Resultado por operação", "Resultado por ativo",
                    "Resultado por período", "Resultado por horário de entrada"};
   Fonte(10, true);
   T(g_w / 2, top + S(4), tit[g_sub], C_TXT, TA_CENTER | TA_TOP);
   int L = S(24), R = g_w - S(70), T_ = top + S(32), B = ys - S(28);
   if(B - T_ < S(40)) return;
   switch(g_sub)
     {
      case 0: GrafPatrimonio(L, T_, R, B); break;
      case 1: GrafOperacoes(L, T_, R, B); break;
      case 2: GrafAtivos(L, T_, R, B); break;
      case 3: GrafPeriodo(L, T_, R, B); break;
      case 4: GrafHorario(L, T_, R, B); break;
     }
  }

//+------------------------------------------------------------------+
//| estado, janela, CSV                                              |
//+------------------------------------------------------------------+
double Assinatura() { return InpPeriodo * 1e9 + InpLargura * 1e5 + InpAltura * 10 + InpFonte + InpX * 1e-3 + InpY * 1e-7; }
double GV(string k, double padrao) { string n = g_gv + k; return GlobalVariableCheck(n) ? GlobalVariableGet(n) : padrao; }
void   GS(string k, double v) { GlobalVariableSet(g_gv + k, v); }

void SalvaEstado()
  {
   GS("sig", Assinatura());
   GS("x", g_x); GS("y", g_y); GS("w", g_w); GS("h", g_h);
   GS("aba", g_aba); GS("sub", g_sub); GS("per", g_per); GS("min", g_min ? 1 : 0);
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

void Mensagem(string s) { g_msg = s; g_msgAte = TimeLocal() + 6; }

string CsvNum(double v, int dig) { string s = DoubleToString(v, dig); StringReplace(s, ".", ","); return s; }

void Exporta()
  {
   string nome = StringFormat("Relatorio_%I64d_%s.csv", AccountInfoInteger(ACCOUNT_LOGIN), TimeToString(TimeLocal(), TIME_DATE));
   StringReplace(nome, ".", "-"); StringReplace(nome, "-csv", ".csv");
   int h = FileOpen(nome, FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(h == INVALID_HANDLE) { Mensagem("Erro ao gravar CSV (" + (string)GetLastError() + ")"); return; }
   FileWrite(h, "Ativo", "Abertura", "Fechamento", "Duracao", "Lado", "Qtd", "PrecoCompra", "PrecoVenda", "Medio",
             "ResBruto", "ResPts", "Comissao", "Taxas", "ResLiquido", "Acumulado");
   for(int j = 0; j < ArraySize(g_vis); j++)
     {
      Op o = g_ops[g_vis[j]];
      int dg = Digitos(o.sym);
      FileWrite(h, o.sym, TimeToString(o.abre, TIME_DATE | TIME_SECONDS), TimeToString(o.fecha, TIME_DATE | TIME_SECONDS),
                Dur((double)(o.fecha - o.abre)), o.lado > 0 ? "C" : "V", CsvNum(o.lado > 0 ? o.volC : o.volV, 2),
                o.volC > 0 ? CsvNum(o.valC / o.volC, dg) : "", o.volV > 0 ? CsvNum(o.valV / o.volV, dg) : "",
                o.entradas > 1 ? "Sim" : "Nao", CsvNum(o.bruto, 2), CsvNum(Pts(o), 2), CsvNum(o.com, 2),
                CsvNum(o.taxa, 2), CsvNum(Liq(o), 2), CsvNum(g_acum[j], 2));
     }
   FileClose(h);
   Mensagem("CSV salvo em MQL5\\Files\\" + nome);
  }

//+------------------------------------------------------------------+
//| mouse                                                            |
//+------------------------------------------------------------------+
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

void Rola(int linhas)
  {
   if(g_aba != 1) return;
   int n = ArraySize(g_ord);
   int novo = MathMax(0, MathMin(g_scroll + linhas, n - g_visRows));
   if(novo != g_scroll) { g_scroll = novo; Desenha(); }
  }

void Clique(int lx, int ly, int x, int y)
  {
   string z = ZonaEm(lx, ly);
   bool tinhaDrop = g_drop != 0;
   if(StringFind(z, "at:") == 0)
     {
      int i = (int)StringToInteger(StringSubstr(z, 3));
      g_ativo = (i == 0) ? "" : g_ativos[i - 1];
      g_drop = 0; g_scroll = 0; Calcula(); Desenha(); return;
     }
   if(StringFind(z, "per:") == 0)
     {
      g_per = (int)StringToInteger(StringSubstr(z, 4));
      g_drop = 0; g_scroll = 0; Calcula(); SalvaEstado(); Desenha(); return;
     }
   g_drop = 0;
   if(StringFind(z, "aba") == 0)
     {
      g_aba = (int)StringToInteger(StringSubstr(z, 3));
      if(g_min) { g_min = false; AplicaGeometria(); }
      SalvaEstado();
     }
   else if(StringFind(z, "sub") == 0)  { g_sub = (int)StringToInteger(StringSubstr(z, 3)); SalvaEstado(); }
   else if(z == "dropat")              { if(!tinhaDrop) g_drop = 1; }
   else if(z == "dropper")             { if(!tinhaDrop) g_drop = 2; }
   else if(z == "min")                 { g_min = !g_min; AplicaGeometria(); SalvaEstado(); }
   else if(z == "fechar")              { ChartIndicatorDelete(0, 0, NOME); return; }
   else if(z == "csv")                 Exporta();
   else if(StringFind(z, "col:") == 0)
     {
      int k = (int)StringToInteger(StringSubstr(z, 4));
      if(k == g_sortCol) g_sortDir = -g_sortDir;
      else { g_sortCol = k; g_sortDir = (k == 0) ? 1 : -1; }
      g_scroll = 0; Ordena();
     }
   else if(z == "pgup")  g_scroll -= g_visRows;
   else if(z == "pgdn")  g_scroll += g_visRows;
   else if(z == "thumb") { g_modo = 3; g_my0 = y; g_sc0 = g_scroll; }
   else if(z == "grip")  { g_modo = 2; g_mx0 = x; g_my0 = y; g_ow = g_w; g_oh = g_h; }
   else if(ly < AlturaBarra()) { g_modo = 1; g_mx0 = x; g_my0 = y; g_ox = g_x; g_oy = g_y; }
   Desenha();
  }

void Arrasta(int x, int y)
  {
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
      int w = MathMax(S(620), g_ow + (x - g_mx0)), h = MathMax(S(360), g_oh + (y - g_my0));
      if(w != g_w || h != g_h) { g_w = w; g_h = h; AplicaGeometria(); Desenha(); }
     }
   else if(g_modo == 3)
     {
      int n = ArraySize(g_ord), maxSc = n - g_visRows;
      if(maxSc <= 0 || g_sbH <= g_thH) return;
      int novo = g_sc0 + (int)MathRound((double)(y - g_my0) * maxSc / (g_sbH - g_thH));
      novo = MathMax(0, MathMin(novo, maxSc));
      if(novo != g_scroll) { g_scroll = novo; Desenha(); }
     }
  }

void Mouse(int x, int y, int estado)
  {
   bool dentro = Dentro(x, y);
   if(dentro && !g_sobre)
     {
      g_sobre = true;
      g_scrollChart = ChartGetInteger(0, CHART_MOUSE_SCROLL);
      ChartSetInteger(0, CHART_MOUSE_SCROLL, false);
     }
   else if(!dentro && g_sobre && g_modo == 0)
     {
      g_sobre = false;
      ChartSetInteger(0, CHART_MOUSE_SCROLL, g_scrollChart);
     }
   bool esq = (estado & 1) != 0, ant = (g_btnAnt & 1) != 0;
   g_btnAnt = estado;
   if(esq && !ant)
     {
      if(dentro) Clique(x - g_x, y - g_y, x, y);
      else if(g_drop != 0) { g_drop = 0; Desenha(); }
     }
   else if(esq && g_modo != 0) Arrasta(x, y);
   else if(!esq && g_modo != 0)
     {
      g_modo = 0;
      SalvaEstado();
      if(!dentro && g_sobre) { g_sobre = false; ChartSetInteger(0, CHART_MOUSE_SCROLL, g_scrollChart); }
     }
  }

//+------------------------------------------------------------------+
//| eventos                                                          |
//+------------------------------------------------------------------+
int OnInit()
  {
   IndicatorSetString(INDICATOR_SHORTNAME, NOME);
   g_esc = MathMax(0.6, InpFonte / 9.0);
   g_gv  = PFX + (string)ChartID() + "_";
   bool usaSalvo = GlobalVariableCheck(g_gv + "sig") && MathAbs(GV("sig", 0) - Assinatura()) < 1e-9;
   g_x   = usaSalvo ? (int)GV("x", InpX) : InpX;
   g_y   = usaSalvo ? (int)GV("y", InpY) : InpY;
   g_w   = usaSalvo ? (int)GV("w", S(InpLargura)) : S(InpLargura);
   g_h   = usaSalvo ? (int)GV("h", S(InpAltura)) : S(InpAltura);
   g_per = usaSalvo ? (int)GV("per", InpPeriodo) : InpPeriodo;
   g_aba = (int)GV("aba", 0);
   g_sub = (int)GV("sub", 0);
   g_min = usaSalvo && GV("min", 0) != 0;
   LimitaNaTela();

   string cur = AccountInfoString(ACCOUNT_CURRENCY);
   g_moeda = (cur == "BRL") ? "R$" : (cur == "USD") ? "US$" : (cur == "EUR") ? "€" : cur;

   ObjectDelete(0, g_obj);
   if(!cv.CreateBitmapLabel(0, 0, g_obj, g_x, g_y, g_w, g_min ? AlturaBarra() : g_h, COLOR_FORMAT_XRGB_NOALPHA))
      return INIT_FAILED;
   ObjectSetInteger(0, g_obj, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, g_obj, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, g_obj, OBJPROP_ZORDER, 1000);
   ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, true);
   ChartSetInteger(0, CHART_EVENT_MOUSE_WHEEL, true);

   Reconstroi();
   Calcula();
   Desenha();
   SalvaEstado();
   EventSetTimer(2);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_sobre) ChartSetInteger(0, CHART_MOUSE_SCROLL, g_scrollChart);
   SalvaEstado();
   cv.Destroy();
   ChartRedraw();
  }

int OnCalculate(const int rates_total, const int prev_calculated, const int begin, const double &price[])
  {
   return rates_total;
  }

void OnTimer()
  {
   static datetime ultimo = 0;
   bool redesenha = false;
   if(HistorySelect(0, Agora() + 86400) && HistoryDealsTotal() != g_nDeals)
     {
      Reconstroi();
      Calcula();
      redesenha = true;
      ultimo = TimeLocal();
     }
   else if(TimeLocal() - ultimo >= 60)   // virada de dia/semana muda o período
     {
      Calcula();
      redesenha = true;
      ultimo = TimeLocal();
     }
   if(g_msg != "" && TimeLocal() > g_msgAte) { g_msg = ""; redesenha = true; }
   if(redesenha && g_modo == 0) Desenha();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_MOUSE_MOVE)
      Mouse((int)lparam, (int)dparam, (int)StringToInteger(sparam));
   else if(id == CHARTEVENT_MOUSE_WHEEL)
     {
      int x = (int)(short)lparam, y = (int)(short)(lparam >> 16);
      if(Dentro(x, y)) Rola(dparam > 0 ? -3 : 3);
     }
   else if(id == CHARTEVENT_CHART_CHANGE)
     {
      int ox = g_x, oy = g_y;
      LimitaNaTela();
      if(ox != g_x || oy != g_y) AplicaGeometria();
     }
  }
//+------------------------------------------------------------------+
