import { useState } from 'react';

const HAPPY_FACE_SVG_COUNT = 3;
const SAD_FACE_SVG_COUNT = 6;

const randomFace = (isHappy) => {
    if (isHappy) {
        const rand = Math.floor(Math.random() * HAPPY_FACE_SVG_COUNT) + 1;
        return "happy" + rand;
    }

    const rand = Math.floor(Math.random() * SAD_FACE_SVG_COUNT) + 1;
    return "sad" + rand;
}

const Faces = (props) => {

    const { isHappy, className } = props;
    const [face, setFace] = useState(() => randomFace(isHappy));
    const [prevIsHappy, setPrevIsHappy] = useState(isHappy);

    if (prevIsHappy !== isHappy) {
        setPrevIsHappy(isHappy);
        setFace(randomFace(isHappy));
    }

    return (
        <>
            {face && <svg className={className || "app-logo"}>
               
                    <use href={"#" + face} />
               
            </svg>}

        </>
    );
}

export default Faces;
