import { useEffect, useMemo } from 'react';
import { RoundedBox } from '@react-three/drei';
import { createWatchFaceTexture } from './proceduralTextures.js';

export default function SmartwatchModel({
  position = [-1.24, 1.18, 0.2],
  rotation = [0.16, 0.32, -0.18],
}) {
  const faceTex = useMemo(() => createWatchFaceTexture(), []);

  useEffect(() => {
    return () => faceTex.dispose();
  }, [faceTex]);

  return (
    <group position={position} rotation={rotation}>
      {/* Upper & lower strap */}
      <RoundedBox args={[0.28, 0.36, 0.05]} radius={0.02} smoothness={3} position={[0, 0.32, -0.02]}>
        <meshStandardMaterial color="#1E293B" metalness={0.2} roughness={0.68} />
      </RoundedBox>
      <RoundedBox args={[0.28, 0.36, 0.05]} radius={0.02} smoothness={3} position={[0, -0.32, -0.02]}>
        <meshStandardMaterial color="#1E293B" metalness={0.2} roughness={0.68} />
      </RoundedBox>

      {/* Titanium watch case */}
      <RoundedBox args={[0.42, 0.48, 0.11]} radius={0.075} smoothness={5}>
        <meshStandardMaterial color="#475569" metalness={0.9} roughness={0.2} />
      </RoundedBox>

      {/* Glowing OLED ring display */}
      <mesh position={[0, 0, 0.058]}>
        <planeGeometry args={[0.35, 0.40]} />
        <meshStandardMaterial
          map={faceTex}
          emissive="#2563EB"
          emissiveMap={faceTex}
          emissiveIntensity={0.95}
          roughness={0.08}
          metalness={0.2}
        />
      </mesh>

      {/* Digital crown */}
      <mesh rotation={[0, 0, Math.PI / 2]} position={[0.23, 0.07, 0]}>
        <cylinderGeometry args={[0.042, 0.042, 0.05, 16]} />
        <meshStandardMaterial color="#22D3EE" emissive="#22D3EE" emissiveIntensity={1.2} />
      </mesh>
    </group>
  );
}
