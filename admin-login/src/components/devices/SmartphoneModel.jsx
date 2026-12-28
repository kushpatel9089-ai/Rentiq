import { useEffect, useMemo } from 'react';
import { RoundedBox } from '@react-three/drei';
import { createPhoneScreenTexture } from './proceduralTextures.js';

export default function SmartphoneModel({
  position = [1.54, 0.34, 0.22],
  rotation = [-0.08, -0.44, 0.09],
}) {
  const screenTex = useMemo(() => createPhoneScreenTexture(), []);

  useEffect(() => {
    return () => screenTex.dispose();
  }, [screenTex]);

  return (
    <group position={position} rotation={rotation}>
      {/* Titanium rounded body */}
      <RoundedBox args={[0.62, 1.24, 0.068]} radius={0.052} smoothness={5}>
        <meshStandardMaterial color="#334155" metalness={0.88} roughness={0.2} />
      </RoundedBox>

      {/* Screen */}
      <mesh position={[0, 0, 0.036]}>
        <planeGeometry args={[0.55, 1.16]} />
        <meshStandardMaterial
          map={screenTex}
          emissive="#3B82F6"
          emissiveMap={screenTex}
          emissiveIntensity={0.78}
          roughness={0.1}
          metalness={0.22}
        />
      </mesh>

      {/* Rear camera island */}
      <RoundedBox args={[0.24, 0.26, 0.022]} radius={0.03} smoothness={3} position={[-0.14, 0.42, -0.04]}>
        <meshStandardMaterial color="#0F172A" metalness={0.78} roughness={0.22} />
      </RoundedBox>

      {/* Cyan side button accent */}
      <mesh position={[0.316, 0.18, 0]}>
        <boxGeometry args={[0.012, 0.18, 0.024]} />
        <meshStandardMaterial
          color="#22D3EE"
          emissive="#22D3EE"
          emissiveIntensity={1.5}
          toneMapped={false}
        />
      </mesh>
    </group>
  );
}
