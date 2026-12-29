import { useEffect, useRef, useState } from 'react';

function formatTime(seconds, timeFormat) {
    const time = new Date(Math.max(0, seconds) * 1000).toISOString();
    if (timeFormat === "seconds") {
        return time.substring(17, 19);
    }

    return time.substring(11, 19);
}

function getDateDiff(startDate) {
    return Math.round((new Date() - startDate) / 1000);
}

function isTimerComplete(startDate, numberSeconds, isIncrement) {
    if (startDate === null) {
        return false;
    }

    return isIncrement
        ? getDateDiff(startDate) >= numberSeconds
        : numberSeconds - getDateDiff(startDate) <= 0
}

export default function Timer(props) {

    const {
        numberSeconds = 10,
        isIncrement = true,
        isVisible = true,
        isActive = false,
        onTimerCompleted,
        timeFormat,
        onStartDateSet,
        restartKey,
        className,
        startDate = null
    } = props;

    const [seconds, setSeconds] = useState(isIncrement ? 0 : numberSeconds);
    const startDateRef = useRef(startDate);
    const prevActiveRef = useRef(false);
    const prevRestartKeyRef = useRef(restartKey);
    const onTimerCompletedRef = useRef(onTimerCompleted);
    const onStartDateSetRef = useRef(onStartDateSet);

    useEffect(() => {
        onTimerCompletedRef.current = onTimerCompleted;
        onStartDateSetRef.current = onStartDateSet;
    });

    useEffect(() => {
        if (startDate !== null) {
            startDateRef.current = startDate;
        }
    }, [startDate]);

    useEffect(() => {
        if ((!prevActiveRef.current && isActive) || prevRestartKeyRef.current !== restartKey || (isActive && startDateRef.current === null)) {
            const date = new Date();
            if (isIncrement) {
                date.setSeconds(date.getSeconds() - 1);
            }

            startDateRef.current = date;
            onStartDateSetRef.current && onStartDateSetRef.current(date);
        }

        prevActiveRef.current = isActive;
        prevRestartKeyRef.current = restartKey;

        if (!isActive) {
            return;
        }

        const interval = setInterval(() => {
            const diff = getDateDiff(startDateRef.current);
            setSeconds(isIncrement ? diff : numberSeconds - diff);

            if (isTimerComplete(startDateRef.current, numberSeconds, isIncrement)) {
                onTimerCompletedRef.current && onTimerCompletedRef.current();
                const date = new Date();
                date.setSeconds(date.getSeconds() + 1);
                startDateRef.current = date;
            }
        }, 1000);

        return () => clearInterval(interval);
    }, [isActive, restartKey, numberSeconds, isIncrement]);

    return (
        <>
            {isVisible &&
                <span className={className}>
                    {formatTime(seconds, timeFormat)}
                </span>}
        </>
    );
}
