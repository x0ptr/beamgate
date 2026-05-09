-module(beamgate_session_sup).
-behaviour(supervisor).
-export([start_link/0, init/1, start_client/1]).

start_link() ->
    supervisor:start_link({local, ?MODULE}, ?MODULE, []).

start_client(Socket) ->
    supervisor:start_child(?MODULE, [Socket]).

init([]) ->
    SupFlags = #{strategy => simple_one_for_one, intensity => 5, period => 10},
    ChildSpecs = [
        #{id => session_worker,
          start => {beamgate_session, start_link, []},
          restart => temporary,
          type => worker}
    ],
    {ok, {SupFlags, ChildSpecs}}.