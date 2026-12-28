import { useEffect, useMemo } from 'react';
import { RoundedBox } from '@react-three/drei';
import { createKeyboardTexture, createLaptopScreenTexture } from './proceduralTextures.js';

export default function LaptopModel({ position = [0, 0.12, -0.32], rotation = [-0.04, -0.18, 0] }) {
  const screenTex = useMemo(() => createLaptopScreenTexture(), []);
  const kbTex = useMemo(() => createKeyboardTexture(), []);

  useEffect(() => {
    return () => {
      screenTex.dispose();
      kbTex.dispose();
    };
  }, [screenTex, kbTex]);

  return (
    <group position={position} rotation={rotation}>
      {/* Unibody base chassis */}
      <RoundedBox args={[2.05, 0.085, 1.38]} radius={0.032} smoothness={4} position={[0, 0, 0]}>
        <meshStandardMaterial color="#1E293B" metalness={0.86} roughness={0.22} />
      </RoundedBox>

      {/* Keyboard deck texture */}
      <mesh rotation={[-Math.PI / 2, 0, 0]} position={[0, 0.046, 0.02]}>
        <planeGeometry args={[1.88, 1.18]} />
        <meshStandardMaterial map={kbTex} roughness={0.55} metalness={0.2} />
      </mesh>

      {/* Hinge cylinder */}
      <mesh rotation={[0, 0, Math.PI / 2]} position={[0, 0.045, -0.66]}>
        <cylinderGeometry args={[0.042, 0.042, 1.56, 20]} />
        <meshStandardMaterial color="#0F172A" metalness={0.9} roughness={0.2} />
      </mesh>

      {/* Display lid angled back slightly */}
      <group position={[0, 0.045, -0.66]} rotation={[-0.26, 0, 0]}>
        <RoundedBox args={[2.05, 1.32, 0.055]} radius={0.028} smoothness={4} position={[0, 0.66, 0]}>
          <meshStandardMaterial color="#162038" metalness={0.85} roughness={0.22} />
        </RoundedBox>

        {/* Glass display panel */}
        <mesh position={[0, 0.67, 0.031]}>
          <planeGeometry args={[1.91, 1.19]} />
          <meshStandardMaterial
            map={screenTex}
            emissive="#4C1D95"
            emissiveMap={screenTex}
            emissiveIntensity={0.88}
            roughness={0.12}
            metalness={0.25}
          />
        </mesh>

        {/* Subtle glowing edge highlight on top bezel */}
        <mesh position={[0, 1.315, 0]}>
          <boxGeometry args={[1.96, 0.012, 0.02]} />
          <meshStandardMaterial
            color="#67E8F9"
            emissive="#22D3EE"
            emissiveIntensity={1.6}
            toneMapped={false}
          />
        </mesh>
      </group>
    </group>
  );
}
