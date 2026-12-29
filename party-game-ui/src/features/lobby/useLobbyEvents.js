import { useEffect, useRef } from 'react';
import {
    handlePopupMessage,
    handleJoin,
    handleReconnect,
    onRouteToGame
} from '../lobby/lobbySlice';
import { SOCKET_CONNECTED, SOCKET_DISCONNECTED } from '../phoenix/phoenixMiddleware';
import { channelPush } from '../phoenix/phoenixMiddleware';
import { syncPresenceDiff, syncPresenceState } from '../presence/presenceSlice';
import { usePhoenixEvents } from '../phoenix/usePhoenix';
import { useDispatch, useSelector } from 'react-redux';
import { message } from './../chat/chatSlice';



const events = (topic) => [
    {
        event: 'handle_game_server_message',
        dispatcher: handlePopupMessage(),
        topic,
    },
    {
        event: 'handle_room_owner_change',
        dispatcher: handleReconnect(),
        topic,
    },
    {
        event: 'visiblity_change',
        dispatcher: handleReconnect(),
        topic
    },
    {
        event: 'handle_reconnect',
        dispatcher: handleReconnect(),
        topic,
    },
    {
        event: 'route_to_game',
        dispatcher: onRouteToGame(),
        topic
    },
    {
        event: 'presence_state',
        dispatcher: syncPresenceState(),
        topic
    },
    {
        event: 'presence_diff',
        dispatcher: syncPresenceDiff(),
        topic
    },
    {
        event: 'handle_join',
        dispatcher: handleJoin(),
        topic,
    },
    {
        event: 'chat',
        dispatcher: message(),
        topic,
    }
]
export default function useLobbyEvents() {
    const dispatch = useDispatch();
    const gameCode = useSelector(state => state.lobby.gameCode);
    const socketStatus = useSelector(state => state.phoenix.socket.status);
    usePhoenixEvents(`lobby:${gameCode}`, events, { isPersisted: true });
    const isDisconnectedRef = useRef(false);
    /**
     * If the client goes offline, we need to elect a new game owner.
     * If the client comes back online, sync the new game owner.
     * In the future will have to resync the entire game but for now this
     * will keep things moving.
     */
    useEffect(() => {
        if (socketStatus === null) {
            return;
        }

        if (socketStatus === SOCKET_CONNECTED && isDisconnectedRef.current) {
            isDisconnectedRef.current = false;
            dispatch(channelPush({
                topic: `lobby:${gameCode}`,
                event: "handle_reconnect"
            }));
            return;
        }

        if (socketStatus === SOCKET_DISCONNECTED && !isDisconnectedRef.current) {
            isDisconnectedRef.current = true;
            return;
        }

    }, [socketStatus, dispatch, gameCode])
}
