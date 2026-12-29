import { useEffect, useState, useCallback } from 'react';
import Timer from '../common/Timer';
import { getPresences } from '../presence/presenceSlice';
import { useSelector } from 'react-redux';


export default function NewGamePrompt(props) {
    const {
        onStartGame,
        isNewGamePrompt,
        seconds = 10,
        text = "Waiting For Players ",
        header = "" } = props;

    const [isTimerActive, setIsTimerActive] = useState(isNewGamePrompt);
    const [isTimerVisible, setIsTimerVisible] = useState(false);
    const [countDownMessage, setCountDownMessage] = useState(text);
    const [prevProps, setPrevProps] = useState({ isNewGamePrompt, text });

    const presenceList = useSelector(getPresences);

    if (prevProps.isNewGamePrompt !== isNewGamePrompt || prevProps.text !== text) {
        const promptChanged = prevProps.isNewGamePrompt !== isNewGamePrompt;
        const textChanged = prevProps.text !== text;
        setPrevProps({ isNewGamePrompt, text });
        if (promptChanged) {
            setIsTimerActive(isNewGamePrompt);
        }
        if (textChanged) {
            setCountDownMessage(text);
        }
    }

    const missingPlayersCount = presenceList.filter(presence => presence.location != "game").length;
    const countDownSeconds = missingPlayersCount === 0 ? 2 : seconds;

    const onTimerCompleted = useCallback(() => {
        if (isTimerActive) {
            onStartGame && onStartGame();
            setIsTimerActive(false);

        }
    }, [isTimerActive, onStartGame]);

    useEffect(() => {
        if (presenceList.length === 1) {
            const timer = setTimeout(() => {
                onTimerCompleted();
            }, 0);
            return () => clearTimeout(timer);
        }

        //// Sometimes events are lost if they are sent right after channelJoin.        
        if (missingPlayersCount === 0) {
            const timer = setTimeout(() => {
                setCountDownMessage("Ready")
                setIsTimerVisible(false);
            }, 1000);

            return () => clearTimeout(timer);
        } else {
            const timer = setTimeout(() => {
                setCountDownMessage("Waiting For Players: ")
                setIsTimerVisible(true);
            }, 1000);

            return () => clearTimeout(timer);
        }
    }, [missingPlayersCount, onTimerCompleted, presenceList.length]);


    return (
        <>
            {isTimerActive &&

                <div className='overlay'>
                    <div className='flex-grid flex-center align-center app'>
                        <div className='flex-row flex-center'>
                            <h2 className=''>{header}</h2>
                        </div>
                        <div className='flex-row flex-center'>
                            <h2>{countDownMessage}
                                <Timer numberSeconds={countDownSeconds}
                                    isIncrement={false}
                                    isVisible={isTimerVisible}
                                    isActive={isTimerActive}
                                    timeFormat="seconds"
                                    onTimerCompleted={onTimerCompleted}
                                />
                            </h2>
                        </div>
                        <div>
                            <ul className="ul-nostyle">
                                {presenceList.map((x, i) => <li key={i}>{x.name}</li>)}
                            </ul>
                        </div>
                    </div>
                </div>
            }

            {!isTimerActive && props.children}
        </>
    );
}
