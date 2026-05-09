-module(beamgate_router).
-behaviour(gen_server).

-export([start_link/0, lookup/1, reload_routes/0]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2]).

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

lookup(Domain) ->
    case ets:lookup(routing_table, Domain) of
        [{Domain, TargetPort, WebhookUrl, AuthUrl}] ->
            {ok, TargetPort, WebhookUrl, AuthUrl};
        [] ->
            {error, not_found}
    end.

reload_routes() ->
    gen_server:call(?MODULE, reload).

init([]) ->
    ets:new(routing_table, [set, named_table, public, {read_concurrency, true}]),

    case application:get_env(beamgate_core, routes) of
        {ok, Routes} ->
            [ets:insert(routing_table, normalize_route(Route)) || Route <- Routes];
        undefined ->
            ok
    end,
    {ok, #{}}.

handle_call(reload, _From, State) ->
    case file:consult("config/sys.config") of
        {ok, [Config]} ->
            AppConfig = proplists:get_value(beamgate_core, Config, []),
            NewRoutes = proplists:get_value(routes, AppConfig, []),

            ets:delete_all_objects(routing_table),
            [ets:insert(routing_table, normalize_route(Route)) || Route <- NewRoutes],
            {reply, ok, State};
        {error, Reason} ->
            {reply, {error, Reason}, State}
    end;

handle_call(_Request, _From, State) -> {reply, ok, State}.
handle_cast(_Msg, State) -> {noreply, State}.
handle_info(_Info, State) -> {noreply, State}.

normalize_route({Domain, Port}) ->
    {Domain, Port, undefined, undefined};
normalize_route({Domain, Port, WebhookUrl}) ->
    {Domain, Port, WebhookUrl, undefined};
normalize_route({Domain, Port, WebhookUrl, AuthUrl}) ->
    {Domain, Port, WebhookUrl, AuthUrl}.