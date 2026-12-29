import { useEffect } from 'react';

import { Outlet, useLocation } from 'react-router';
import ReactGA4 from 'react-ga4';

const isEnabled = Boolean(import.meta.env.PROD && import.meta.env.VITE_GA4_MEASUREMENT_ID);

export default function GoogleAnalytics() {

    const location = useLocation();

    useEffect(() => {
        if (!isEnabled) {
            return;
        }

        ReactGA4.initialize(import.meta.env.VITE_GA4_MEASUREMENT_ID)
    }, []);

    useEffect(() => {
        if (!isEnabled) {
            return;
        }

        ReactGA4.send({ hitType: 'pageview', page: location.pathname + location.search })
    }, [location]);


    return (
        <>
            <Outlet></Outlet>
        </>
    );
}
