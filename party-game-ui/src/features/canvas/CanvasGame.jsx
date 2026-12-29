import { useEffect, useState } from 'react';
import CanvasUI from './CanvasUI';
import { channelPush } from '../phoenix/phoenixMiddleware';
import { useDispatch, useSelector } from 'react-redux';
import { sendEvent } from '../phoenix/usePhoenix';
import { clearCanvas, clearCommand } from './canvasUtils';
import { getPresenceUsers } from '../presence/presenceSlice';
import { selectGameOwner } from '../lobby/lobbySlice';

export default function CanvasDrawGame() {

    const dispatch = useDispatch();
    const playerName = useSelector(state => state.lobby.playerName);
    const gameCode = useSelector(state => state.lobby.gameCode);
    const selectedGame = useSelector(state => state.lobby.selectedGame);
    const turn = useSelector(state => state.canvas.turn);
    const winner = useSelector(state => state.canvas.winner);
    const word = useSelector(state => state.canvas.word);
    const settings = useSelector(state => state.canvas.settings);
    const isOver = useSelector(state => state.canvas.isOver);
    const games = useSelector(state => state.creative.games);
    const players = useSelector(getPresenceUsers);
    const isGameOwner = useSelector(selectGameOwner);
    const canvasChannel = `canvas:${gameCode}`;
    const [isTimerActive, setIsTimerActive] = useState(true);
    const [isNewGamePrompt, setIsNewGamePrompt] = useState(true);
    const [prevTimerDeps, setPrevTimerDeps] = useState({ word, turn, winner });
    const isEditable = playerName == turn;

    if (prevTimerDeps.word !== word || prevTimerDeps.turn !== turn || prevTimerDeps.winner !== winner) {
        const wordOrTurnChanged = prevTimerDeps.word !== word || prevTimerDeps.turn !== turn;
        setPrevTimerDeps({ word, turn, winner });
        if (winner) {
            setIsTimerActive(false);
        } else if (wordOrTurnChanged) {
            setIsTimerActive(true);
        }
    }

    /**
     * If game owner quits and only 1 person is left,
     * and its not their turn, make it their turn.
     */
    useEffect(() => {
        if (players.length === 1 && turn !== '' && turn !== playerName) {
            onNextClick();
        }
    }, [players, turn, playerName]);

    function onTimerCompleted() {
        setIsTimerActive(false);
    }

    function onGuessSubmit(guess) {
        dispatch(channelPush(sendEvent(canvasChannel, { guess }, "guess")));
    }

    function onStartClick() {
        setIsTimerActive(true);
        setIsNewGamePrompt(false);

        if (isGameOwner) {
            dispatch(channelPush(sendEvent(canvasChannel, getGame(), winner == "" ? "new_game" : "next_turn")));
        }
    }

    function onNextClick() {
        onClearClick();
        dispatch(channelPush(sendEvent(canvasChannel, {}, "next_turn")));
    }

    function onClearClick() {
        clearCanvas('paint-canvas');
        dispatch(channelPush(sendEvent(canvasChannel, clearCommand, "commands")));
    }

    function getGame() {
        const matching = games.find(x => x.game.name === selectedGame.name);
        const serverSettings = { difficulty: settings.difficulty, roundTime: settings.roundTime };
        return typeof matching === 'undefined'
            ? { settings: serverSettings, name: selectedGame.name, type: selectedGame.type }
            : { settings: serverSettings, name: selectedGame.name, type: selectedGame.type, words: matching.game.words }
    }

    return (
        <>
            {isOver && <div>No More words for creative game!</div>}
            <CanvasUI
                onTimerCompleted={onTimerCompleted}
                onGuessSubmit={onGuessSubmit}
                onStartClick={onStartClick}
                onNextClick={onNextClick}
                isEditable={isEditable}
                isTimerActive={isTimerActive}
                timerSeconds={settings.roundTime}
                isNewGamePrompt={isNewGamePrompt}
                isGuessInputDisplayed={playerName != turn}
                isGuessListDisplayed={players.length > 1}
                players={players}
                playerWaitMessage={`Guessing word for: ${turn}`}
                playerDrawMessage={`Draw: ${word}`}
                word={word}
                turn={turn}
                winner={winner}
                game="canvas_game"
            />
        </>)
}
