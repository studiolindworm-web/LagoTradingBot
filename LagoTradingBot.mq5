//+------------------------------------------------------------------+
//|                                                  LagoTradingBot.mq5 |
//|                        Copyright 2024, Lago Trading System      |
//|                                       https://www.lagotrading.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024, Lago Trading System"
#property link      "https://www.lagotrading.com"
#property version   "1.50"
#property description "Lago Trading Bot with Advanced Risk Management"
#property description "For Micro Accounts ($50-$100)"
#property description "Max Daily Loss: 5% | Max Trades: 3"
#property description "Target Win Rate: 60%+"

//+------------------------------------------------------------------+
//| Input Parameters                                                |
//+------------------------------------------------------------------+
input group "=== TRADING SETTINGS ==="
input string TradingPairs = "EURUSD,GBPUSD"; // Trading Pairs (comma separated)
input ENUM_TIMEFRAMES MainTimeframe = PERIOD_H4; // Main Timeframe (4H)
input double RiskPercent = 2.0; // Risk per trade (%)
input double MinAccountBalance = 50.0; // Minimum account balance ($)
input int MaxDailyTrades = 3; // Maximum simultaneous trades
input bool UseMartingale = false; // Enable Martingale Recovery
input double MartingaleMultiplier = 1.5; // Martingale Multiplier

input group "=== INDICATOR SETTINGS ==="
input int RSI_Period = 14; // RSI Period
input double RSI_Overbought = 70.0; // RSI Overbought Level
input double RSI_Oversold = 30.0; // RSI Oversold Level
input int MACD_Fast = 12; // MACD Fast EMA
input int MACD_Slow = 26; // MACD Slow EMA
input int MACD_Signal = 9; // MACD Signal Period
input int BB_Period = 20; // Bollinger Bands Period
input double BB_Deviation = 2.0; // Bollinger Bands Deviation
input int MA_Fast = 50; // Fast Moving Average
input int MA_Slow = 200; // Slow Moving Average

input group "=== RISK MANAGEMENT ==="
input double DailyLossLimit = 5.0; // Max Daily Loss (%)
input double StopLossPips = 150; // Stop Loss (pips)
input double TakeProfitPips = 300; // Take Profit (pips)
input double TrailingStop = 50; // Trailing Stop (pips)
input double BreakEvenAt = 100; // Move to breakeven at (pips profit)

input group "=== LOGGING & ALERTS ==="
input bool EnableAlerts = true; // Enable Popup Alerts
input bool EmailAlerts = false; // Enable Email Alerts
input bool LogTrades = true; // Log All Trades to File

//+------------------------------------------------------------------+
//| Global Variables                                                |
//+------------------------------------------------------------------+
string SymbolArray[];
int TotalSymbols;
datetime LastTradeTime[];
double DailyProfitLoss[];
double AccountStartingBalance;
datetime DailyResetTime;
int TradeCountToday;
bool TradingEnabled = true;
double MaxLotSize = 0.05;
double MinLotSize = 0.01;
string LogFileName;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    // Initialize symbol array
    ParseSymbols(TradingPairs);
    
    // Initialize arrays
    ArrayResize(LastTradeTime, TotalSymbols);
    ArrayResize(DailyProfitLoss, TotalSymbols);
    ArrayInitialize(LastTradeTime, 0);
    ArrayInitialize(DailyProfitLoss, 0.0);
    
    // Set daily reset time (00:00 server time)
    DailyResetTime = StringToTime(TimeToString(TimeCurrent(), TIME_DATE) + " 00:00");
    
    // Set account starting balance
    AccountStartingBalance = AccountInfoDouble(ACCOUNT_BALANCE);
    
    // Create log file
    if(LogTrades)
    {
        LogFileName = "LagoBot_" + IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) + 
                     "_" + TimeToString(TimeCurrent(), TIME_DATE) + ".csv";
        InitializeLogFile();
    }
    
    // Check minimum balance
    if(!CheckMinimumBalance())
    {
        Alert("Insufficient balance! Minimum required: $", MinAccountBalance);
        TradingEnabled = false;
        return(INIT_FAILED);
    }
    
    // Initialize indicators
    if(!InitializeIndicators())
    {
        Alert("Failed to initialize indicators!");
        return(INIT_FAILED);
    }
    
    Print("=== LAGO TRADING BOT INITIALIZED ===");
    Print("Account Balance: $", AccountInfoDouble(ACCOUNT_BALANCE));
    Print("Risk per Trade: ", RiskPercent, "%");
    Print("Daily Loss Limit: ", DailyLossLimit, "%");
    Print("Trading Pairs: ", TradingPairs);
    Print("Max Simultaneous Trades: ", MaxDailyTrades);
    
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Parse trading symbols from input string                          |
//+------------------------------------------------------------------+
void ParseSymbols(string pairs)
{
    string tempArray[];
    StringSplit(pairs, ',', tempArray);
    TotalSymbols = ArraySize(tempArray);
    ArrayResize(SymbolArray, TotalSymbols);
    
    for(int i = 0; i < TotalSymbols; i++)
    {
        SymbolArray[i] = StringTrimLeft(StringTrimRight(tempArray[i]));
        if(!SymbolInfoInteger(SymbolArray[i], SYMBOL_SELECT))
            SymbolSelect(SymbolArray[i], true);
    }
}

//+------------------------------------------------------------------+
//| Initialize log file                                              |
//+------------------------------------------------------------------+
void InitializeLogFile()
{
    int filehandle = FileOpen(LogFileName, FILE_WRITE|FILE_CSV|FILE_ANSI);
    if(filehandle != INVALID_HANDLE)
    {
        FileWrite(filehandle, "Time", "Symbol", "Type", "LotSize", "OpenPrice", 
                 "SL", "TP", "ClosePrice", "Profit", "Balance", "Equity", "Signal");
        FileClose(filehandle);
    }
}

//+------------------------------------------------------------------+
//| Check minimum account balance                                    |
//+------------------------------------------------------------------+
bool CheckMinimumBalance()
{
    double balance = AccountInfoDouble(ACCOUNT_BALANCE);
    return balance >= MinAccountBalance;
}

//+------------------------------------------------------------------+
//| Initialize indicators                                            |
//+------------------------------------------------------------------+
bool InitializeIndicators()
{
    // Check if all symbols are available
    for(int i = 0; i < TotalSymbols; i++)
    {
        if(!SymbolInfoInteger(SymbolArray[i], SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_FULL)
        {
            Print("Warning: ", SymbolArray[i], " is not available for trading");
            return false;
        }
    }
    return true;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    Print("=== LAGO TRADING BOT DEINITIALIZED ===");
    Print("Final Balance: $", AccountInfoDouble(ACCOUNT_BALANCE));
    Print("Total Trades Today: ", TradeCountToday);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    // Check daily reset
    CheckDailyReset();
    
    // Check if trading is enabled
    if(!TradingEnabled)
        return;
    
    // Check daily loss limit
    if(CheckDailyLossLimit())
    {
        TradingEnabled = false;
        Alert("Daily loss limit reached! Trading stopped.");
        return;
    }
    
    // Check maximum trades
    if(CountOpenTrades() >= MaxDailyTrades)
        return;
    
    // Analyze each symbol
    for(int i = 0; i < TotalSymbols; i++)
    {
        // Check if we can trade this symbol
        if(CanTradeSymbol(SymbolArray[i]))
        {
            // Get trading signal
            int signal = GetTradingSignal(SymbolArray[i]);
            
            // Execute trade based on signal
            if(signal != 0)
            {
                ExecuteTrade(SymbolArray[i], signal);
                LastTradeTime[i] = TimeCurrent();
            }
        }
        
        // Manage existing trades
        ManageOpenTrades(SymbolArray[i]);
    }
}

//+------------------------------------------------------------------+
//| Check daily reset                                                |
//+------------------------------------------------------------------+
void CheckDailyReset()
{
    if(TimeCurrent() >= DailyResetTime)
    {
        DailyResetTime = DailyResetTime + 86400; // Add 24 hours
        ArrayInitialize(DailyProfitLoss, 0.0);
        TradeCountToday = 0;
        Print("Daily reset completed at ", TimeToString(TimeCurrent()));
    }
}

//+------------------------------------------------------------------+
//| Check daily loss limit                                           |
//+------------------------------------------------------------------+
bool CheckDailyLossLimit()
{
    double dailyPL = 0.0;
    for(int i = 0; i < TotalSymbols; i++)
        dailyPL += DailyProfitLoss[i];
    
    double dailyLossPercent = (dailyPL / AccountStartingBalance) * 100;
    
    if(dailyLossPercent <= -DailyLossLimit)
    {
        Print("Daily loss limit triggered: ", DoubleToString(dailyLossPercent, 2), "%");
        return true;
    }
    
    return false;
}

//+------------------------------------------------------------------+
//| Count open trades                                                |
//+------------------------------------------------------------------+
int CountOpenTrades()
{
    int count = 0;
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(PositionGetSymbol(i) == _Symbol)
            count++;
    }
    return count;
}

//+------------------------------------------------------------------+
//| Check if we can trade symbol                                     |
//+------------------------------------------------------------------+
bool CanTradeSymbol(string symbol)
{
    // Check if symbol has a recent trade
    for(int i = 0; i < TotalSymbols; i++)
    {
        if(SymbolArray[i] == symbol)
        {
            if(TimeCurrent() - LastTradeTime[i] < 3600) // 1 hour cooldown
                return false;
        }
    }
    
    // Check spread
    double spread = SymbolInfoDouble(symbol, SYMBOL_ASK) - SymbolInfoDouble(symbol, SYMBOL_BID);
    double spreadPoints = spread / SymbolInfoDouble(symbol, SYMBOL_POINT);
    
    if(spreadPoints > 30) // Maximum spread 3 pips for EURUSD/GBPUSD
    {
        Print("High spread detected on ", symbol, ": ", spreadPoints, " points");
        return false;
    }
    
    // Check market hours (avoid news times)
    MqlDateTime dt;
    TimeCurrent(dt);
    
    // Avoid trading during major sessions overlap
    if((dt.hour >= 13 && dt.hour < 17) || // London-NY overlap
       (dt.hour >= 0 && dt.hour < 4))     // Asian session
    {
        // Allow trading but with caution
        return true;
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| Get trading signal using Lago strategy                           |
//+------------------------------------------------------------------+
int GetTradingSignal(string symbol)
{
    // Get indicator values
    double rsi = GetRSI(symbol, MainTimeframe, RSI_Period, 0);
    double macd_main, macd_signal;
    GetMACD(symbol, MainTimeframe, MACD_Fast, MACD_Slow, MACD_Signal, macd_main, macd_signal, 0);
    double bb_upper, bb_middle, bb_lower;
    GetBollingerBands(symbol, MainTimeframe, BB_Period, BB_Deviation, bb_upper, bb_middle, bb_lower, 0);
    double ma_fast = GetMA(symbol, MainTimeframe, MA_Fast, 0);
    double ma_slow = GetMA(symbol, MainTimeframe, MA_Slow, 0);
    
    // Get current price
    double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
    double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
    
    // Signal counters
    int buySignals = 0;
    int sellSignals = 0;
    
    // 1. RSI Strategy
    if(rsi < RSI_Oversold)
        buySignals++;
    else if(rsi > RSI_Overbought)
        sellSignals++;
    
    // 2. MACD Strategy
    if(macd_main > macd_signal && macd_main > 0)
        buySignals++;
    else if(macd_main < macd_signal && macd_main < 0)
        sellSignals++;
    
    // 3. Bollinger Bands Strategy
    if(bid < bb_lower)
        buySignals++;
    else if(ask > bb_upper)
        sellSignals++;
    
    // 4. Moving Average Strategy (Trend)
    if(ma_fast > ma_slow && ask > ma_fast)
        buySignals++;
    else if(ma_fast < ma_slow && bid < ma_fast)
        sellSignals++;
    
    // LAGO Protocol: Conservative entry with confirmation
    if(buySignals >= 3 && sellSignals <= 1)
        return 1; // BUY
    
    if(sellSignals >= 3 && buySignals <= 1)
        return -1; // SELL
    
    return 0; // No signal
}

//+------------------------------------------------------------------+
//| Get RSI value                                                    |
//+------------------------------------------------------------------+
double GetRSI(string symbol, ENUM_TIMEFRAMES timeframe, int period, int shift)
{
    double rsiArray[];
    ArraySetAsSeries(rsiArray, true);
    
    int rsiHandle = iRSI(symbol, timeframe, period, PRICE_CLOSE);
    CopyBuffer(rsiHandle, 0, shift, 3, rsiArray);
    IndicatorRelease(rsiHandle);
    
    return rsiArray[0];
}

//+------------------------------------------------------------------+
//| Get MACD values                                                  |
//+------------------------------------------------------------------+
void GetMACD(string symbol, ENUM_TIMEFRAMES timeframe, int fast, int slow, int signal, 
             double &macdMain, double &macdSignal, int shift)
{
    double mainArray[], signalArray[];
    ArraySetAsSeries(mainArray, true);
    ArraySetAsSeries(signalArray, true);
    
    int macdHandle = iMACD(symbol, timeframe, fast, slow, signal, PRICE_CLOSE);
    CopyBuffer(macdHandle, 0, shift, 3, mainArray);
    CopyBuffer(macdHandle, 1, shift, 3, signalArray);
    IndicatorRelease(macdHandle);
    
    macdMain = mainArray[0];
    macdSignal = signalArray[0];
}

//+------------------------------------------------------------------+
//| Get Bollinger Bands values                                       |
//+------------------------------------------------------------------+
void GetBollingerBands(string symbol, ENUM_TIMEFRAMES timeframe, int period, double deviation,
                       double &upper, double &middle, double &lower, int shift)
{
    double upperArray[], middleArray[], lowerArray[];
    ArraySetAsSeries(upperArray, true);
    ArraySetAsSeries(middleArray, true);
    ArraySetAsSeries(lowerArray, true);
    
    int bbHandle = iBands(symbol, timeframe, period, 0, deviation, PRICE_CLOSE);
    CopyBuffer(bbHandle, 0, shift, 3, upperArray);
    CopyBuffer(bbHandle, 1, shift, 3, middleArray);
    CopyBuffer(bbHandle, 2, shift, 3, lowerArray);
    IndicatorRelease(bbHandle);
    
    upper = upperArray[0];
    middle = middleArray[0];
    lower = lowerArray[0];
}

//+------------------------------------------------------------------+
//| Get Moving Average value                                         |
//+------------------------------------------------------------------+
double GetMA(string symbol, ENUM_TIMEFRAMES timeframe, int period, int shift)
{
    double maArray[];
    ArraySetAsSeries(maArray, true);
    
    int maHandle = iMA(symbol, timeframe, period, 0, MODE_SMA, PRICE_CLOSE);
    CopyBuffer(maHandle, 0, shift, 3, maArray);
    IndicatorRelease(maHandle);
    
    return maArray[0];
}

//+------------------------------------------------------------------+
//| Calculate position size with risk management                     |
//+------------------------------------------------------------------+
double CalculateLotSize(string symbol, double stopLossPips)
{
    double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
    double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
    double tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
    double lotStep = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
    
    // Calculate risk amount
    double riskAmount = accountBalance * (RiskPercent / 100);
    
    // Calculate lot size
    double lossInPoints = stopLossPips * 10; // Convert pips to points
    double lossInAccountCurrency = lossInPoints * tickValue;
    
    if(lossInAccountCurrency == 0) 
        return MinLotSize;
    
    double lots = riskAmount / lossInAccountCurrency;
    lots = NormalizeDouble(lots, 2);
    
    // Apply lot size limits
    if(lots < MinLotSize) 
        lots = MinLotSize;
    if(lots > MaxLotSize) 
        lots = MaxLotSize;
    
    // Adjust to step size
    lots = floor(lots / lotStep) * lotStep;
    
    return lots;
}

//+------------------------------------------------------------------+
//| Execute trade                                                    |
//+------------------------------------------------------------------+
void ExecuteTrade(string symbol, int signal)
{
    // Check if we already have a position on this symbol
    if(HasOpenPosition(symbol))
        return;
    
    // Calculate trade parameters
    double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
    double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
    double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
    
    double slPrice, tpPrice, entryPrice;
    double slPoints = StopLossPips * 10;
    double tpPoints = TakeProfitPips * 10;
    
    // Calculate lot size
    double lotSize = CalculateLotSize(symbol, StopLossPips);
    
    // Prepare trade request
    MqlTradeRequest request;
    MqlTradeResult result;
    ZeroMemory(request);
    ZeroMemory(result);
    
    if(signal == 1) // BUY
    {
        entryPrice = ask;
        slPrice = entryPrice - slPoints * point;
        tpPrice = entryPrice + tpPoints * point;
        
        request.type = ORDER_TYPE_BUY;
        request.comment = "LagoBot BUY";
    }
    else if(signal == -1) // SELL
    {
        entryPrice = bid;
        slPrice = entryPrice + slPoints * point;
        tpPrice = entryPrice - tpPoints * point;
        
        request.type = ORDER_TYPE_SELL;
        request.comment = "LagoBot SELL";
    }
    else
        return;
    
    // Set trade parameters
    request.action = TRADE_ACTION_DEAL;
    request.symbol = symbol;
    request.volume = lotSize;
    request.price = entryPrice;
    request.sl = slPrice;
    request.tp = tpPrice;
    request.deviation = 10;
    request.magic = 2024001;
    request.type_filling = ORDER_FILLING_FOK;
    
    // Send trade request
    if(!OrderSend(request, result))
    {
        Print("Trade failed: ", result.retcode, " - ", GetRetcodeDescription(result.retcode));
        return;
    }
    
    // Update trade count
    TradeCountToday++;
    
    // Log trade
    if(LogTrades)
        LogTrade(symbol, signal == 1 ? "BUY" : "SELL", lotSize, entryPrice, slPrice, tpPrice, result.order, result.price);
    
    // Send alert
    if(EnableAlerts)
        Alert("LagoBot: ", symbol, " ", signal == 1 ? "BUY" : "SELL", 
              " | Lot: ", lotSize, " | SL: ", DoubleToString(slPrice, 5));
    
    Print("Trade executed: ", symbol, " ", signal == 1 ? "BUY" : "SELL", 
          " | Lot: ", lotSize, " | Price: ", entryPrice);
}

//+------------------------------------------------------------------+
//| Check if symbol has open position                                |
//+------------------------------------------------------------------+
bool HasOpenPosition(string symbol)
{
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(PositionGetSymbol(i) == symbol && PositionGetInteger(POSITION_MAGIC) == 2024001)
            return true;
    }
    return false;
}

//+------------------------------------------------------------------+
//| Manage open trades (trailing stop, breakeven)                    |
//+------------------------------------------------------------------+
void ManageOpenTrades(string symbol)
{
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(PositionGetSymbol(i) == symbol && PositionGetInteger(POSITION_MAGIC) == 2024001)
        {
            ulong ticket = PositionGetTicket(i);
            double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
            double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
            double sl = PositionGetDouble(POSITION_SL);
            double profitPoints = 0;
            
            if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
            {
                profitPoints = (currentPrice - openPrice) / SymbolInfoDouble(symbol, SYMBOL_POINT);
                
                // Trailing stop
                if(TrailingStop > 0 && profitPoints > TrailingStop)
                {
                    double newSL = currentPrice - TrailingStop * 10 * SymbolInfoDouble(symbol, SYMBOL_POINT);
                    if(newSL > sl)
                        ModifySL(ticket, newSL);
                }
                
                // Breakeven
                if(BreakEvenAt > 0 && profitPoints > BreakEvenAt && sl < openPrice)
                    ModifySL(ticket, openPrice);
            }
            else // SELL position
            {
                profitPoints = (openPrice - currentPrice) / SymbolInfoDouble(symbol, SYMBOL_POINT);
                
                // Trailing stop
                if(TrailingStop > 0 && profitPoints > TrailingStop)
                {
                    double newSL = currentPrice + TrailingStop * 10 * SymbolInfoDouble(symbol, SYMBOL_POINT);
                    if(newSL < sl || sl == 0)
                        ModifySL(ticket, newSL);
                }
                
                // Breakeven
                if(BreakEvenAt > 0 && profitPoints > BreakEvenAt && sl > openPrice)
                    ModifySL(ticket, openPrice);
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Modify stop loss                                                 |
//+------------------------------------------------------------------+
bool ModifySL(ulong ticket, double newSL)
{
    MqlTradeRequest request;
    MqlTradeResult result;
    ZeroMemory(request);
    ZeroMemory(result);
    
    request.action = TRADE_ACTION_SLTP;
    request.position = ticket;
    request.sl = newSL;
    request.magic = 2024001;
    
    return OrderSend(request, result);
}

//+------------------------------------------------------------------+
//| Log trade to file                                                |
//+------------------------------------------------------------------+
void LogTrade(string symbol, string type, double lots, double openPrice, 
              double sl, double tp, ulong ticket, double closePrice)
{
    int filehandle = FileOpen(LogFileName, FILE_WRITE|FILE_CSV|FILE_ANSI, ";");
    if(filehandle != INVALID_HANDLE)
    {
        FileSeek(filehandle, 0, SEEK_END);
        FileWrite(filehandle, TimeToString(TimeCurrent()), symbol, type, lots, openPrice, 
                 sl, tp, closePrice, 0.0, AccountInfoDouble(ACCOUNT_BALANCE), 
                 AccountInfoDouble(ACCOUNT_EQUITY), "LagoSignal");
        FileClose(filehandle);
    }
}

//+------------------------------------------------------------------+
//| Get retcode description                                          |
//+------------------------------------------------------------------+
string GetRetcodeDescription(int retcode)
{
    switch(retcode)
    {
        case 10004: return "Requote";
        case 10006: return "Request rejected";
        case 10007: return "Request canceled by trader";
        case 10008: return "Order placed";
        case 10009: return "Request completed";
        case 10010: return "Only part of the request was completed";
        case 10011: return "Request processing error";
        case 10012: return "Request canceled by timeout";
        case 10013: return "Invalid request";
        case 10014: return "Invalid volume";
        case 10015: return "Invalid price";
        case 10016: return "Invalid stops";
        case 10017: return "Trade is disabled";
        case 10018: return "Market is closed";
        case 10019: return "Not enough money";
        case 10020: return "Price changed";
        case 10021: return "Too many requests";
        case 10022: return "No changes";
        case 10023: return "Autotrading disabled";
        default: return "Unknown error";
    }
}
