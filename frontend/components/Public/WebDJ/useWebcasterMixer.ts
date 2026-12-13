import { useEventListener, useIntervalFn, useTimeoutFn } from "@vueuse/core";
import {
    type Cueable,
    Mixer,
    StreamOptions,
    StreamState,
} from "@webcast.js/webcaster";
import { computed, ref, shallowRef, watch } from "vue";
import { useNotify } from "~/components/Common/Toasts/useNotify.ts";
import createRequiredInjectionState from "~/functions/createRequiredInjectionState.ts";
import { useTranslate } from "~/vendor/gettext";

export type WebcasterMetadata = {
    artist: string;
    title: string;
};

export const isEmptyMetadata = (metadata: WebcasterMetadata): boolean =>
    metadata.artist.trim() === "" && metadata.title.trim() === "";

export type WebcasterLevels = readonly [left: number, right: number];

// Webcaster floors levels at -60 dBFS
export const silentLevels: WebcasterLevels = [-60, -60];

const DUCK_TICK_MS = 30;
const DUCK_HOLD_MS = 500;
const DUCK_ATTACK_MS = 80;
const DUCK_RELEASE_MS = 700;

export const [useProvideWebcasterMixer, useInjectWebcasterMixer] =
    createRequiredInjectionState(() => {
        const mixer = new Mixer();

        const state = shallowRef<StreamState>("idle");
        const cued = shallowRef<Cueable | null>(null);

        const isIdle = computed(() => state.value === "idle");

        useEventListener(mixer, "change", () => {
            cued.value = mixer.cued;
            state.value = mixer.state;
        });

        const { notifySuccess, notifyError } = useNotify();
        const { $gettext } = useTranslate();

        let isStopping = false;
        let previousState: StreamState = "idle";

        // LS checks credentials after socket opens so we get no direct rejections for them
        const {
            start: startAuthWindow,
            stop: stopAuthWindow,
            isPending: isAwaitingAuth,
        } = useTimeoutFn(
            () => {
                if (mixer.state === "live") {
                    notifySuccess($gettext("Web DJ connected!"));
                }
            },
            1000,
            { immediate: false },
        );

        useEventListener(mixer, "status", () => {
            switch (mixer.state) {
                case "live":
                    startAuthWindow();
                    break;

                case "idle":
                    if (!isStopping) {
                        notifyError(
                            isAwaitingAuth.value
                                ? $gettext(
                                      "The Web DJ could not start streaming. Check that the username & password are correct.",
                                  )
                                : previousState === "live"
                                  ? $gettext("The Web DJ was disconnected.")
                                  : $gettext(
                                        "The Web DJ could not start streaming.",
                                    ),
                        );
                    }

                    stopAuthWindow();
                    isStopping = false;
                    break;
            }

            previousState = mixer.state;
        });

        const stopStream = () => {
            if (!isIdle.value) {
                isStopping = true;
                mixer.stopStream();
            }
        };

        const startStream = (options: StreamOptions) => {
            mixer.startStream(options);
        };

        const setCrossfade = (position: number) => {
            mixer.setCrossfade(position);
        };

        const toggleGlobalCue = () => {
            mixer.toggleCue(mixer);
        };

        const isGlobalCued = computed(() => cued.value === mixer);

        const currentMetadata = shallowRef<WebcasterMetadata>({
            artist: "",
            title: "",
        });

        const sendMetadata = (newMetadata: WebcasterMetadata) => {
            if (isEmptyMetadata(newMetadata)) {
                return;
            }

            mixer.sendMetadata(newMetadata);
            currentMetadata.value = newMetadata;
        };

        watch(state, (newState, oldState) => {
            if (newState === "live" && newState !== oldState) {
                // Stream just went live; send metadata.
                sendMetadata(currentMetadata.value);
            }
        });

        // Ducking: lower the playlists while the microphone is picking up sound.
        const duckEnabled = ref<boolean>(false);
        const duckAmount = ref<number>(70); // Percent of reduction applied to the playlists.
        const duckThreshold = ref<number>(-40); // Microphone level (dBFS) that triggers ducking.
        const micLevel = shallowRef<number>(silentLevels[0]); // Loudest microphone channel (dBFS).
        const duckFactor = shallowRef<number>(1); // Multiplier applied to playlist gain (1 = no ducking).

        let lastLoud = 0;

        useIntervalFn(() => {
            const now = performance.now();

            if (duckEnabled.value && micLevel.value > duckThreshold.value) {
                lastLoud = now;
            }

            const active = duckEnabled.value && now - lastLoud < DUCK_HOLD_MS;
            const target = active ? 1 - duckAmount.value / 100 : 1;

            const tau =
                target < duckFactor.value ? DUCK_ATTACK_MS : DUCK_RELEASE_MS;
            const next =
                duckFactor.value +
                (target - duckFactor.value) *
                    (1 - Math.exp(-DUCK_TICK_MS / tau));
            const settled = Math.abs(next - target) < 0.005 ? target : next;

            if (settled !== duckFactor.value) {
                duckFactor.value = settled;
            }
        }, DUCK_TICK_MS);

        return {
            mixer,
            cued,
            isIdle,
            stopStream,
            startStream,
            setCrossfade,
            toggleGlobalCue,
            isGlobalCued,
            currentMetadata,
            sendMetadata,
            duckEnabled,
            duckAmount,
            duckThreshold,
            micLevel,
            duckFactor,
        };
    });
