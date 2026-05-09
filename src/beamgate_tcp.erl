-module(beamgate_tcp).
-export([start/1, init_acceptor/1, accept_loop/1]).

start(Port) ->
    spawn(?MODULE, init_acceptor, [Port]).

init_acceptor(Port) ->
    {ok, ListenSocket} = gen_tcp:listen(Port, [binary, {active, false}, {reuseaddr, true}]),
    io:format("~n[BEAMGATE] Listening on port ~p~n", [Port]),
    accept_loop(ListenSocket).

accept_loop(ListenSocket) ->
    {ok, Socket} = gen_tcp:accept(ListenSocket),
    io:format("[BEAMGATE] Accepted client connection~n", []),

    {ok, Pid} = beamgate_session_sup:start_client(Socket),
    gen_tcp:controlling_process(Socket, Pid),

    accept_loop(ListenSocket).