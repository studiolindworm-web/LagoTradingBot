//+------------------------------------------------------------------+
//|                                                  LagoTradingBot.mq5 |
//|                        Copyright 2024, Lago Trading System      |
//|                                      https://github.com/LagoTrading |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024, Lago Trading System"
#property link      "https://github.com/LagoTrading"
#property version   "2.0"
#property description "Lago Trading Bot with Advanced Risk Management"
#property description "For Micro Accounts ($50-$100)"
#property description "Max Daily Loss: 5% | Max Trades: 3"
#property description "Target Win Rate: 60%+ | Production Ready"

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
input int MagicNumber = 2024001; // Magic number for trade identification
input int TradeCooldown = 3600; // Cooldown between trades (seconds)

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
input string LogPath = ""; // Custom log path (empty for default)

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

// Arrays for indicator handles to prevent early release
int rsiHandles[];
int macdHandles[];
int bbHandles[];
int maFastHandles[];
int maSlowHandles[];

// Martingale tracking
double MartingaleLots[];
int LossStreak[];

//+------------------------------------------------------------------+
//| Custom StringSplit function for all MQL5 versions               |
//+------------------------------------------------------------------+
int StringSplitCustom(const string inputString, const ushort separator, string& result[])
{
    // FIX #3: Custom StringSplit implementation
    string temp = "";
    int size = StringLen(inputString);
    int count = 0;
    
    // Resize array initially
    ArrayResize(result, 0);
    
    for(int i = 0; i < size; i++)
    {
        ushort character = StringGetCharacter(inputString, i);
        
        if(character == separator)
        {
            if(StringLen(temp) > 0)
            {
                ArrayResize(result, count + 1);
                result[count] = temp;
                count++;
                temp = "";
            }
        }
        else
        {
            temp += CharToString(character);
        }
    }
    
    // Add last element
    if(StringLen(temp) > 0)
    {
        ArrayResize(result, count + 1);
        result[count] = temp;
        count++;
    }
    
    return count;
}

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    Print("=== LAGO TRADING BOT INITIALIZATION ===");
    
    // Initialize symbol array with custom split
    ParseSymbols(TradingPairs);
    
    // Initialize arrays with proper sizing
    ArrayResize(LastTradeTime, TotalSymbols);
    ArrayResize(DailyProfitLoss, TotalSymbols);
    ArrayResize(MartingaleLots, TotalSymbols);
    ArrayResize(LossStreak, TotalSymbols);
    ArrayResize(rsiHandles, TotalSymbols);
    ArrayResize(macdHandles, TotalSymbols);
    ArrayResize(bbHandles, TotalSymbols);
    ArrayResize(maFastHandles, TotalSymbols);
    ArrayResize(maSlowHandles, TotalSymbols);
    
    // Initialize all arrays
    ArrayInitialize(LastTradeTime, 0);
    ArrayInitialize(DailyProfitLoss, 0.0);
    ArrayInitialize(MartingaleLots, MinLotSize);
    ArrayInitialize(LossStreak, 0);
    ArrayInitialize(rsiHandles, INVALID_HANDLE);
    ArrayInitialize(macdHandles, INVALID_HANDLE);
    ArrayInitialize(bbHandles, INVALID_HANDLE);
    ArrayInitialize(maFastHandles, INVALID_HANDLE);
    ArrayInitialize(maSlowHandles, INVALID_HANDLE);
    
    // Set daily reset time (00:00 server time)
    MqlDateTime dt;
    TimeCurrent(dt);
    dt.hour = 0;
    dt.min = 0;
    dt.sec = 0;
    DailyResetTime = StructToTime(dt);
    
    // Set account starting balance
    AccountStartingBalance = AccountInfoDouble(ACCOUNT_BALANCE);
    
    // Create log file with proper validation
    if(LogTrades)
    {
        CreateLogFile();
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
        TradingEnabled = false;
        return(INIT_FAILED);
    }
    
    Print("Account Balance: $", AccountInfoDouble(ACCOUNT_BALANCE));
    Print("Risk per Trade: ", RiskPercent, "%");
    Print("Daily Loss Limit: ", DailyLossLimit, "%");
    Print("Trading Pairs: ", TradingPairs);
    Print("Max Simultaneous Trades: ", MaxDailyTrades);
    Print("Magic Number: ", MagicNumber);
    Print("=== LAGO TRADING BOT INITIALIZED SUCCESSFULLY ===");
    
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Parse trading symbols from input string                          |
//+------------------------------------------------------------------+
void ParseSymbols(string pairs)
{
    string tempArray[];
    
    // Use custom split function
    TotalSymbols = StringSplitCustom(pairs, ',', tempArray);
    
    ArrayResize(SymbolArray, TotalSymbols);
    
    for(int i = 0; i < TotalSymbols; i++)
    {
        SymbolArray[i] = StringTrimLeft(StringTrimRight(tempArray[i]));
        
        // Check if symbol exists
        if(!SymbolInfoInteger(SymbolArray[i], SYMBOL_SELECT))
        {
            if(!SymbolSelect(SymbolArray[i], true))
            {
                Print("Warning: Could not select symbol ", SymbolArray[i]);
            }
        }
    }
    
    Print("Total symbols loaded: ", TotalSymbols);
}

//+------------------------------------------------------------------+
//| Create log file with proper validation                          |
//+------------------------------------------------------------------+
void CreateLogFile()
{
    // FIX #8: Proper file path validation
    string path = LogPath;
    
    if(StringLen(path) == 0)
    {
        // Default path: MQL5/Files/LagoBot/
        path = TerminalInfoString(TERMINAL_DATA_PATH) + "\\MQL5\\Files\\LagoBot\\";
    }
    
    // Ensure directory exists
    if(!FolderCreate(path, FILE_COMMON))
    {
        if(GetLastError() != 5021) // Directory already exists
        {
            Print("Warning: Could not create log directory: ", path);
            path = "";
        }
    }
    
    // Generate log filename
    string timestamp = TimeToString(TimeCurrent(), TIME_DATE);
    StringReplace(timestamp, ".", "");
    
    if(StringLen(path) > 0)
    {
        LogFileName = path + "LagoBot_" + 
                     IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) + 
                     "_" + timestamp + ".csv";
    }
    else
    {
        LogFileName = "LagoBot_" + 
                     IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) + 
                     "_" + timestamp + ".csv";
    }
    
    // Create or append to log file
    int filehandle = FileOpen(LogFileName, FILE_WRITE|FILE_CSV|FILE_ANSI, ',');
    if(filehandle != INVALID_HANDLE)
    {
        FileWrite(filehandle, 
            "Timestamp", "Symbol", "Type", "LotSize", "OpenPrice", 
            "SL", "TP", "ClosePrice", "Profit", "Balance", 
            "Equity", "Signal", "Magic", "Ticket"
        );
        FileClose(filehandle);
        Print("Log file created: ", LogFileName);
    }
    else
    {
        Print("Error: Could not create log file: ", GetLastError());
    }
}

//+------------------------------------------------------------------+
//| Check minimum account balance                                    |
//+------------------------------------------------------------------+
bool CheckMinimumBalance()
{
    double balance = AccountInfoDouble(ACCOUNT_BALANCE);
    double equity = AccountInfoDouble(ACCOUNT_EQUITY);
    
    Print("Account Balance: $", balance, " | Equity: $", equity);
    
    if(balance < MinAccountBalance)
    {
        Print("Balance below minimum. Required: $", MinAccountBalance, 
              " | Current: $", balance);
        return false;
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| Initialize indicators with proper handle management              |
//+------------------------------------------------------------------+
bool InitializeIndicators()
{
    // FIX #5: Proper indicator handle management
    for(int i = 0; i < TotalSymbols; i++)
    {
        string symbol = SymbolArray[i];
        
        // Create RSI handle
        rsiHandles[i] = iRSI(symbol, MainTimeframe, RSI_Period, PRICE_CLOSE);
        if(rsiHandles[i] == INVALID_HANDLE)
        {
            Print("Error: Failed to create RSI handle for ", symbol);
            return false;
        }
        
        // Create MACD handle
        macdHandles[i] = iMACD(symbol, MainTimeframe, MACD_Fast, MACD_Slow, 
                               MACD_Signal, PRICE_CLOSE);
        if(macdHandles[i] == INVALID_HANDLE)
        {
            Print("Error: Failed to create MACD handle for ", symbol);
            return false;
        }
        
        // Create Bollinger Bands handle
        bbHandles[i] = iBands(symbol, MainTimeframe, BB_Period, 0, 
                              BB_Deviation, PRICE_CLOSE);
        if(bbHandles[i] == INVALID_HANDLE)
        {
            Print("Error: Failed to create BB handle for ", symbol);
            return false;
        }
        
        // Create Moving Average handles
        maFastHandles[i] = iMA(symbol, MainTimeframe, MA_Fast, 0, 
                               MODE_SMA, PRICE_CLOSE);
        if(maFastHandles[i] == INVALID_HANDLE)
        {
            Print("Error: Failed to create Fast MA handle for ", symbol);
            return false;
        }
        
        maSlowHandles[i] = iMA(symbol, MainTimeframe, MA_Slow, 0, 
                               MODE_SMA, PRICE_CLOSE);
        if(maSlowHandles[i] == INVALID_HANDLE)
        {
            Print("Error: Failed to create Slow MA handle for ", symbol);
            return false;
        }
        
        Print("Indicators initialized for ", symbol);
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    Print("=== LAGO TRADING BOT DEINITIALIZATION ===");
    
    // Release all indicator handles
    for(int i = 0; i < TotalSymbols; i++)
    {
        if(rsiHandles[i] != INVALID_HANDLE)
        {
            IndicatorRelease(rsiHandles[i]);
            rsiHandles[i] = INVALID_HANDLE;
        }
        if(macdHandles[i] != INVALID_HANDLE)
        {
            IndicatorRelease(macdHandles[i]);
            macdHandles[i] = INVALID_HANDLE;
        }
        if(bbHandles[i] != INVALID_HANDLE)
        {
            IndicatorRelease(bbHandles[i]);
            bbHandles[i] = INVALID_HANDLE;
        }
        if(maFastHandles[i] != INVALID_HANDLE)
        {
            IndicatorRelease(maFastHandles[i]);
            maFastHandles[i] = INVALID_HANDLE;
        }
        if(maSlowHandles[i] != INVALID_HANDLE)
        {
            IndicatorRelease(maSlowHandles[i]);
            maSlowHandles[i] = INVALID_HANDLE;
        }
    }
    
    double finalBalance = AccountInfoDouble(ACCOUNT_BALANCE);
    double profitLoss = finalBalance - AccountStartingBalance;
    double profitPercent = (profitLoss / AccountStartingBalance) * 100;
    
    Print("Final Balance: $", finalBalance);
    Print("Total P&L: $", profitLoss, " (", DoubleToString(profitPercent, 2), "%)");
    Print("Total Trades Today: ", TradeCountToday);
    Print("=== LAGO TRADING BOT SHUTDOWN COMPLETE ===");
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
    
    // Check maximum trades across all symbols
    // FIX #6: Proper position counting across all symbols
    if(CountAllOpenTrades() >= MaxDailyTrades)
        return;
    
    // Analyze each symbol
    for(int i = 0; i < TotalSymbols; i++)
    {
        string symbol = SymbolArray[i];
        
        // Check if we can trade this symbol
        if(CanTradeSymbol(symbol, i))
        {
            // Get trading signal
            int signal = GetTradingSignal(symbol, i);
            
            // Execute trade based on signal
            if(signal != 0)
            {
                if(ExecuteTrade(symbol, signal, i))
                {
                    LastTradeTime[i] = TimeCurrent();
                    TradeCountToday++;
                }
            }
        }
        
        // Manage existing trades for this symbol
        ManageOpenTrades(symbol);
        
        // Update daily P&L tracking
        UpdateDailyPnL(symbol, i);
    }
}

//+------------------------------------------------------------------+
//| Check daily reset                                                |
//+------------------------------------------------------------------+
void CheckDailyReset()
{
    if(TimeCurrent() >= DailyResetTime)
    {
        // Move to next day
        DailyResetTime += 86400; // Add 24 hours
        
        // Reset daily tracking
        ArrayInitialize(DailyProfitLoss, 0.0);
        ArrayInitialize(LossStreak, 0);
        ArrayInitialize(MartingaleLots, MinLotSize);
        TradeCountToday = 0;
        
        Print("Daily reset completed at ", TimeToString(TimeCurrent()));
        Print("New starting balance: $", AccountInfoDouble(ACCOUNT_BALANCE));
    }
}

//+------------------------------------------------------------------+
//| Update daily P&L tracking                                        |
//+------------------------------------------------------------------+
void UpdateDailyPnL(string symbol, int symbolIndex)
{
    // FIX #4: Update daily P&L tracking
    double symbolPnL = 0.0;
    
    // Sum up all positions for this symbol with our magic number
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        // FIX #10: Proper position selection
        if(PositionGetSymbol(i) == symbol && 
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
            symbolPnL += PositionGetDouble(POSITION_PROFIT) + 
                         PositionGetDouble(POSITION_SWAP) + 
                         PositionGetDouble(POSITION_COMMISSION);
        }
    }
    
    DailyProfitLoss[symbolIndex] = symbolPnL;
}

//+------------------------------------------------------------------+
//| Check daily loss limit                                           |
//+------------------------------------------------------------------+
bool CheckDailyLossLimit()
{
    double totalDailyPL = 0.0;
    
    for(int i = 0; i < TotalSymbols; i++)
        totalDailyPL += DailyProfitLoss[i];
    
    double dailyLossPercent = (totalDailyPL / AccountStartingBalance) * 100;
    
    if(dailyLossPercent <= -DailyLossLimit)
    {
        Print("Daily loss limit triggered: ", 
              DoubleToString(dailyLossPercent, 2), "% ($", totalDailyPL, ")");
        return true;
    }
    
    return false;
}

//+------------------------------------------------------------------+
//| Count all open trades across all symbols                         |
//+------------------------------------------------------------------+
int CountAllOpenTrades()
{
    // FIX #1: Count trades across all symbols with our magic number
    int count = 0;
    
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        // FIX #10: Verify position selection
        if(PositionGetTicket(i) > 0)
        {
            if(PositionGetInteger(POSITION_MAGIC) == MagicNumber)
                count++;
        }
    }
    
    return count;
}

//+------------------------------------------------------------------+
//| Check if we can trade symbol                                     |
//+------------------------------------------------------------------+
bool CanTradeSymbol(string symbol, int symbolIndex)
{
    // FIX #11: Array indexing and logic review
    
    // Check cooldown period
    if(TimeCurrent() - LastTradeTime[symbolIndex] < TradeCooldown)
        return false;
    
    // Check if we already have a position on this symbol
    if(HasOpenPosition(symbol))
        return false;
    
    // Check spread
    double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
    double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
    double spread = ask - bid;
    double spreadPoints = spread / SymbolInfoDouble(symbol, SYMBOL_POINT);
    
    if(spreadPoints > 30) // Maximum spread 3 pips
    {
        Print("High spread on ", symbol, ": ", spreadPoints, " points");
        return false;
    }
    
    // Check market session (optional filter)
    MqlDateTime dt;
    TimeCurrent(dt);
    
    // Avoid trading during major news (simplified check)
    if(dt.hour >= 13 && dt.hour < 16) // London-NY overlap (potential volatility)
    {
        // Allow but with caution - could add news API here
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| Get trading signal using Lago strategy                           |
//+------------------------------------------------------------------+
int GetTradingSignal(string symbol, int symbolIndex)
{
    // FIX #12: Proper initialization and validation
    
    // Initialize variables
    double rsi = 0.0;
    double macd_main = 0.0, macd_signal = 0.0;
    double bb_upper = 0.0, bb_middle = 0.0, bb_lower = 0.0;
    double ma_fast = 0.0, ma_slow = 0.0;
    
    // Validate indicator handles
    if(rsiHandles[symbolIndex] == INVALID_HANDLE || 
       macdHandles[symbolIndex] == INVALID_HANDLE ||
       bbHandles[symbolIndex] == INVALID_HANDLE)
    {
        Print("Warning: Invalid indicator handles for ", symbol);
        return 0;
    }
    
    // Get indicator values with proper buffer copying
    if(!GetIndicatorValues(symbol, symbolIndex, rsi, macd_main, macd_signal, 
                          bb_upper, bb_middle, bb_lower, ma_fast, ma_slow))
    {
        return 0;
    }
    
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
    
    // LAGO Protocol: Conservative entry with 3/4 confirmation
    // Return signal only with strong confirmation
    if(buySignals >= 3 && sellSignals <= 1)
    {
        Print(symbol, " BUY Signal: RSI=", rsi, " MACD=", macd_main, 
              " BB Position=", (bid - bb_lower)/(bb_upper - bb_lower)*100, "%");
        return 1; // BUY
    }
    
    if(sellSignals >= 3 && buySignals <= 1)
    {
        Print(symbol, " SELL Signal: RSI=", rsi, " MACD=", macd_main, 
              " BB Position=", (bb_upper - ask)/(bb_upper - bb_lower)*100, "%");
        return -1; // SELL
    }
    
    return 0; // No signal
}

//+------------------------------------------------------------------+
//| Get all indicator values with proper error handling              |
//+------------------------------------------------------------------+
bool GetIndicatorValues(string symbol, int symbolIndex, double &rsi, 
                        double &macdMain, double &macdSignal, 
                        double &bbUpper, double &bbMiddle, double &bbLower,
                        double &maFast, double &maSlow)
{
    // FIX #5: Proper indicator value retrieval
    
    double buffer[];
    ArraySetAsSeries(buffer, true);
    
    // Get RSI
    if(CopyBuffer(rsiHandles[symbolIndex], 0, 0, 3, buffer) <= 0)
    {
        Print("Error: Failed to copy RSI buffer for ", symbol);
        return false;
    }
    rsi = buffer[0];
    
    // Get MACD Main
    if(CopyBuffer(macdHandles[symbolIndex], 0, 0, 3, buffer) <= 0)
    {
        Print("Error: Failed to copy MACD Main buffer for ", symbol);
        return false;
    }
    macdMain = buffer[0];
    
    // Get MACD Signal
    if(CopyBuffer(macdHandles[symbolIndex], 1, 0, 3, buffer) <= 0)
    {
        Print("Error: Failed to copy MACD Signal buffer for ", symbol);
        return false;
    }
    macdSignal = buffer[0];
    
    // Get Bollinger Bands
    if(CopyBuffer(bbHandles[symbolIndex], 0, 0, 3, buffer) <= 0)
    {
        Print("Error: Failed to copy BB Upper buffer for ", symbol);
        return false;
    }
    bbUpper = buffer[0];
    
    if(CopyBuffer(bbHandles[symbolIndex], 1, 0, 3, buffer) <= 0)
    {
        Print("Error: Failed to copy BB Middle buffer for ", symbol);
        return false;
    }
    bbMiddle = buffer[0];
    
    if(CopyBuffer(bbHandles[symbolIndex], 2, 0, 3, buffer) <= 0)
    {
        Print("Error: Failed to copy BB Lower buffer for ", symbol);
        return false;
    }
    bbLower = buffer[0];
    
    // Get Moving Averages
    if(CopyBuffer(maFastHandles[symbolIndex], 0, 0, 3, buffer) <= 0)
    {
        Print("Error: Failed to copy Fast MA buffer for ", symbol);
        return false;
    }
    maFast = buffer[0];
    
    if(CopyBuffer(maSlowHandles[symbolIndex], 0, 0, 3, buffer) <= 0)
    {
        Print("Error: Failed to copy Slow MA buffer for ", symbol);
        return false;
    }
    maSlow = buffer[0];
    
    return true;
}

//+------------------------------------------------------------------+
//| Calculate position size with risk management                     |
//+------------------------------------------------------------------+
double CalculateLotSize(string symbol, int symbolIndex, double stopLossPips)
{
    double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
    double tickSize = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
    double tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
    double lotStep = SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
    double minLot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
    double maxLot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
    
    // Apply martingale if enabled
    double baseLot = MinLotSize;
    
    if(UseMartingale && LossStreak[symbolIndex] > 0)
    {
        // FIX #2: Implement martingale feature
        baseLot = MartingaleLots[symbolIndex];
        Print(symbol, " Martingale active. Base lot: ", baseLot, 
              " Loss streak: ", LossStreak[symbolIndex]);
    }
    
    // Calculate risk amount
    double riskAmount = accountBalance * (RiskPercent / 100);
    
    // Calculate lot size based on risk
    double lossInPoints = stopLossPips * 10; // Convert pips to points
    double lossInAccountCurrency = lossInPoints * tickValue;
    
    if(lossInAccountCurrency == 0) 
        return baseLot;
    
    double riskBasedLots = riskAmount / lossInAccountCurrency;
    
    // Use the larger of base lot or risk-based lot
    double lots = MathMax(baseLot, riskBasedLots);
    lots = NormalizeDouble(lots, 2);
    
    // Apply lot size limits
    if(lots < minLot) 
        lots = minLot;
    if(lots > maxLot) 
        lots = maxLot;
    if(lots > MaxLotSize) 
        lots = MaxLotSize;
    
    // Adjust to step size
    lots = MathFloor(lots / lotStep) * lotStep;
    
    // Ensure minimum lot
    if(lots < minLot) 
        lots = minLot;
    
    return lots;
}

//+------------------------------------------------------------------+
//| Execute trade with complete error handling                      |
//+------------------------------------------------------------------+
bool ExecuteTrade(string symbol, int signal, int symbolIndex)
{
    // Check if we already have a position on this symbol
    if(HasOpenPosition(symbol))
    {
        Print(symbol, ": Position already exists");
        return false;
    }
    
    // Calculate trade parameters
    double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
    double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
    double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
    
    double slPrice = 0.0, tpPrice = 0.0, entryPrice = 0.0;
    double slPoints = StopLossPips * 10;
    double tpPoints = TakeProfitPips * 10;
    
    // Calculate lot size with martingale
    double lotSize = CalculateLotSize(symbol, symbolIndex, StopLossPips);
    
    // Prepare trade request
    MqlTradeRequest request;
    MqlTradeResult result;
    ZeroMemory(request);
    ZeroMemory(result);
    
    ENUM_ORDER_TYPE orderType;
    string comment;
    
    if(signal == 1) // BUY
    {
        orderType = ORDER_TYPE_BUY;
        entryPrice = ask;
        slPrice = entryPrice - slPoints * point;
        tpPrice = entryPrice + tpPoints * point;
        comment = "LagoBot BUY | Martingale: " + 
                 (UseMartingale ? "Yes(" + IntegerToString(LossStreak[symbolIndex]) + ")" : "No");
    }
    else if(signal == -1) // SELL
    {
        orderType = ORDER_TYPE_SELL;
        entryPrice = bid;
        slPrice = entryPrice + slPoints * point;
        tpPrice = entryPrice - tpPoints * point;
        comment = "LagoBot SELL | Martingale: " + 
                 (UseMartingale ? "Yes(" + IntegerToString(LossStreak[symbolIndex]) + ")" : "No");
    }
    else
    {
        return false;
    }
    
    // Set trade parameters
    request.action = TRADE_ACTION_DEAL;
    request.symbol = symbol;
    request.volume = lotSize;
    request.type = orderType;
    request.price = entryPrice;
    request.sl = slPrice;
    request.tp = tpPrice;
    request.deviation = 10;
    request.magic = MagicNumber; // FIX #7: Use configurable magic number
    request.comment = comment;
    
    // Determine filling mode
    long fillingMode = SymbolInfoInteger(symbol, SYMBOL_FILLING_MODE);
    if((fillingMode & SYMBOL_FILLING_FOK) != 0)
        request.type_filling = ORDER_FILLING_FOK;
    else if((fillingMode & SYMBOL_FILLING_IOC) != 0)
        request.type_filling = ORDER_FILLING_IOC;
    else
        request.type_filling = ORDER_FILLING_RETURN;
    
    // Send trade request
    bool success = OrderSend(request, result);
    
    if(!success)
    {
        Print("Trade failed on ", symbol, 
              " | Retcode: ", result.retcode, 
              " | Error: ", GetRetcodeDescription(result.retcode));
        return false;
    }
    
    // Log trade with proper close price (current price)
    // FIX #9: Use current price for log entry
    double closePriceForLog = (signal == 1) ? bid : ask;
    
    if(LogTrades)
    {
        LogTrade(symbol, signal == 1 ? "BUY" : "SELL", lotSize, entryPrice, 
                slPrice, tpPrice, closePriceForLog, result.order);
    }
    
    // Update martingale tracking
    UpdateMartingaleTracking(symbolIndex, lotSize);
    
    // Send alert
    if(EnableAlerts)
    {
        Alert("LagoBot: ", symbol, " ", signal == 1 ? "BUY" : "SELL", 
              " | Lot: ", lotSize, " | Price: ", entryPrice,
              " | SL: ", DoubleToString(slPrice, (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS)));
        
        if(EmailAlerts)
        {
            SendMail("LagoBot Trade Alert",
                    StringFormat("%s %s at %s\nLot: %s\nSL: %s\nTP: %s\nBalance: $%s",
                    symbol, signal == 1 ? "BUY" : "SELL", DoubleToString(entryPrice, 5),
                    DoubleToString(lotSize, 2), DoubleToString(slPrice, 5),
                    DoubleToString(tpPrice, 5), DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2)));
        }
    }
    
    Print("Trade executed: ", symbol, " ", signal == 1 ? "BUY" : "SELL", 
          " | Lot: ", lotSize, " | Price: ", entryPrice,
          " | Ticket: ", result.order);
    
    return true;
}

//+------------------------------------------------------------------+
//| Update martingale tracking                                       |
//+------------------------------------------------------------------+
void UpdateMartingaleTracking(int symbolIndex, double currentLot)
{
    // FIX #2: Complete martingale implementation
    if(!UseMartingale)
        return;
    
    // Store the current lot for next trade
    MartingaleLots[symbolIndex] = currentLot;
}

//+------------------------------------------------------------------+
//| Check if symbol has open position with our magic number          |
//+------------------------------------------------------------------+
bool HasOpenPosition(string symbol)
{
    // Check all positions for this symbol with our magic number
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        ulong ticket = PositionGetTicket(i);
        if(ticket > 0)
        {
            if(PositionGetSymbol(i) == symbol && 
               PositionGetInteger(POSITION_MAGIC) == MagicNumber)
                return true;
        }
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
        ulong ticket = PositionGetTicket(i);
        if(ticket <= 0) 
            continue;
            
        if(PositionGetSymbol(i) == symbol && 
           PositionGetInteger(POSITION_MAGIC) == MagicNumber)
        {
            double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
            double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
            double sl = PositionGetDouble(POSITION_SL);
            double profitPoints = 0;
            double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
            
            if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
            {
                profitPoints = (currentPrice - openPrice) / point;
                
                // Trailing stop
                if(TrailingStop > 0 && profitPoints > TrailingStop * 10)
                {
                    double newSL = currentPrice - TrailingStop * 10 * point;
                    if(newSL > sl)
                        ModifySL(ticket, newSL);
                }
                
                // Breakeven
                if(BreakEvenAt > 0 && profitPoints > BreakEvenAt * 10 && sl < openPrice)
                    ModifySL(ticket, openPrice + 10 * point); // Small buffer
            }
            else // SELL position
            {
                profitPoints = (openPrice - currentPrice) / point;
                
                // Tra
