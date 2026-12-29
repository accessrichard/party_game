import { useState } from 'react';

export default function usePrevious(value) {
    const [tuple, setTuple] = useState([undefined, value]);

    if (tuple[1] !== value) {
        setTuple([tuple[1], value]);
    }

    return tuple[0];
}
  