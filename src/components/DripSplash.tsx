import { useEffect, useRef, useState } from 'react';
import { AccessibilityInfo, Animated, Image, StyleSheet, View } from 'react-native';

import { DRIP_FRAMES } from './dripFrames';

/** Same chocolate as the native splash background (app.json → expo-splash-screen). */
const SPLASH_BACKGROUND = '#261505';
/** Same size as the native splash image (imageWidth 280, 10:3), so the hand-over is seamless. */
const WORDMARK_WIDTH = 280;
const WORDMARK_HEIGHT = 84;

const HOLD_START_MS = 150; // still "Cultivate." for a moment
const FRAME_MS = 45; // 24 frames ≈ 1.1 s of pouring
const HOLD_END_MS = 350; // let the drip settle
const FADE_MS = 350; // then fade into the app

type Props = {
  /** Called once the overlay is on screen, so the still native splash can be hidden underneath. */
  onReady: () => void;
  /** Called when the animation has faded out. */
  onDone: () => void;
};

/**
 * Animated splash: chocolate-milk syrup pours over "Cultivate." and drips down,
 * then the screen fades into the app. Starts from the exact picture of the still
 * native splash, so the switch is invisible.
 */
export function DripSplash({ onReady, onDone }: Props) {
  const [frame, setFrame] = useState(0);
  const opacity = useRef(new Animated.Value(1)).current;

  useEffect(() => {
    let cancelled = false;
    const timers: ReturnType<typeof setTimeout>[] = [];
    const fadeOut = () =>
      Animated.timing(opacity, { toValue: 0, duration: FADE_MS, useNativeDriver: true }).start(() => {
        if (!cancelled) onDone();
      });

    AccessibilityInfo.isReduceMotionEnabled()
      .catch(() => false)
      .then((reduceMotion) => {
        if (cancelled) return;
        if (reduceMotion) {
          // No pouring animation: show the finished wordmark, then fade.
          setFrame(DRIP_FRAMES.length - 1);
          timers.push(setTimeout(fadeOut, HOLD_END_MS));
          return;
        }
        DRIP_FRAMES.forEach((_, i) => {
          if (i === 0) return;
          timers.push(setTimeout(() => !cancelled && setFrame(i), HOLD_START_MS + i * FRAME_MS));
        });
        timers.push(setTimeout(fadeOut, HOLD_START_MS + DRIP_FRAMES.length * FRAME_MS + HOLD_END_MS));
      });

    return () => {
      cancelled = true;
      timers.forEach(clearTimeout);
    };
  }, [opacity, onDone]);

  return (
    <Animated.View
      style={[styles.overlay, { opacity }]}
      onLayout={onReady}
      accessible
      accessibilityLabel="Cultivate."
      pointerEvents="none"
    >
      <View style={styles.wordmark}>
        {/* Every frame is mounted (only one visible), so they are ready before they're shown. */}
        {DRIP_FRAMES.map((source, i) => (
          <Image
            key={i}
            source={source}
            style={[styles.frame, { opacity: i === frame ? 1 : 0 }]}
            resizeMode="contain"
            fadeDuration={0}
          />
        ))}
      </View>
    </Animated.View>
  );
}

const styles = StyleSheet.create({
  overlay: {
    position: 'absolute', top: 0, right: 0, bottom: 0, left: 0,
    backgroundColor: SPLASH_BACKGROUND,
    alignItems: 'center',
    justifyContent: 'center',
    zIndex: 10,
  },
  wordmark: { width: WORDMARK_WIDTH, height: WORDMARK_HEIGHT },
  frame: { position: 'absolute', top: 0, left: 0, width: WORDMARK_WIDTH, height: WORDMARK_HEIGHT },
});
