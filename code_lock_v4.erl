-module(code_lock_v4).

-behaviour(gen_statem).

-export([
    start_link/1,
    button/1,
    change_code/1
]).

-export([
    init/1,
    callback_mode/0,
    terminate/3
]).

-export([
    locked/3,
    open/3,
    suspended/3
]).

-record(data, {
    code,
    remaining,
    wrong = 0
}).

% API

start_link(Code) ->
    gen_statem:start_link({local, code_lock}, ?MODULE, Code, []).

button(Digit) ->
    gen_statem:call(code_lock, {button, Digit}).

change_code(NewCode) ->
    gen_statem:call(code_lock, {change_code, NewCode}).

% gen_statem callbacks

init(Code) ->
    Data = #data{
        code = Code,
        remaining = Code,
        wrong = 0
    },
    {ok, locked, Data}.

callback_mode() ->
    state_functions.

terminate(_Reason, _State, _Data) ->
    ok.

% locked state

locked({call, From}, {button, Digit},
       #data{
           remaining = [Digit]
       } = Data) ->

    Actions = [
        {reply, From, ok},
        {state_timeout, 10000, lock}
    ],

    NewData = Data#data{
        remaining = Data#data.code,
        wrong = 0
    },

    {next_state, open, NewData, Actions};

locked({call, From}, {button, Digit},
       #data{
           remaining = [Digit | Rest]
       } = Data) ->

    Actions = [{reply, From, ok}],

    NewData = Data#data{
        remaining = Rest
    },

    {keep_state, NewData, Actions};

locked({call, From}, {button, _Digit}, Data) ->

    NewWrong = Data#data.wrong + 1,

    case NewWrong of
        3 ->
            Actions = [
                {reply, From, suspended},
                {state_timeout, 10000, unlock_suspend}
            ],

            NewData = Data#data{
                remaining = Data#data.code,
                wrong = 0
            },

            {next_state, suspended, NewData, Actions};

        _ ->
            Actions = [{reply, From, error}],

            NewData = Data#data{
                remaining = Data#data.code,
                wrong = NewWrong
            },

            {keep_state, NewData, Actions}
    end;

locked({call, From}, {change_code, _NewCode}, Data) ->
    {keep_state, Data, [{reply, From, error}]};

locked(_EventType, _EventContent, Data) ->
    {keep_state, Data}.

% open state

open(state_timeout, lock, Data) ->
    {next_state, locked, Data};

open({call, From}, {change_code, NewCode}, Data) ->
    NewData = Data#data{
        code = NewCode,
        remaining = NewCode
    },

    {keep_state, NewData, [{reply, From, ok}]};

open({call, From}, {button, _Digit}, Data) ->
    {keep_state, Data, [{reply, From, open}]};

open(_EventType, _EventContent, Data) ->
    {keep_state, Data}.

% suspended state

suspended(state_timeout, unlock_suspend, Data) ->
    {next_state, locked, Data};

suspended({call, From}, {button, _Digit}, Data) ->
    {keep_state, Data, [{reply, From, suspended}]};

suspended({call, From}, {change_code, _NewCode}, Data) ->
    {keep_state, Data, [{reply, From, suspended}]};

suspended(_EventType, _EventContent, Data) ->
    {keep_state, Data}.