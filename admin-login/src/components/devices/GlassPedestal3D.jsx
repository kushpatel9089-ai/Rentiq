import { useEffect, useMemo, useRef } from 'react';
import { useFrame } from '@react-three/fiber';
import { createPlatformDiscTexture } from './proceduralTextures.js';

/**
 * Luxury glowing frosted-glass pedestal orbited by the 5 rental items.
 */
export default function GlassPedestal3D({ reducedMotion }) {
  const outerTrackRef = useRef();
  const midRingRef = useRef();
  const coreRingRef = useRef();
  const discTex = useMemo(() => createPlatformDiscTexture(), []);

  useEffect(() => {
    return () => discTex.dispose();
  }, [discTex]);

  useFrame((_, delta) => {
    if (reducedMotion) return;
    if (outerTrackRef.current) outerTrackRef.current.rotation.z += delta * 0.16;
    if (midRingRef.current) midRingRef.current.rotation.z -= delta * 0.28;
    if (coreRingRef.current) coreRingRef.current.rotation.y += delta * 0.4;
  });

  return (
    <group position={[0, -0.78, 0]}>
      {/* Frosted glass cylinder body */}
      <mesh position={[0, -0.26, 0]}>
        <cylinderGeometry args={[1.18, 1.32, 0.52, 64]} />
        <meshPhysicalMaterial
          color="#1E254B"
          emissive="#4C1D95"
          emissiveIntensity={0.25}
          metalness={0.18}
          roughness={0.16}
          clearcoat={1}
          clearcoatRoughness={0.08}
          transparent
          opacity={0.42}
        />
      </mesh>

      {/* Luminous inner frosted column core */}
      <mesh position={[0, -0.24, 0]}>
        <cylinderGeometry args={[0.72, 0.88, 0.44, 48]} />
        <meshStandardMaterial
          color="#8B5CF6"
          emissive="#3B82F6"
          emissiveIntensity={0.95}
          transparent
          opacity={0.34}
          roughness={0.25}
        />
      </mesh>

      {/* Etched glass top cap */}
      <mesh rotation={[-Math.PI / 2, 0, 0]} position={[0, 0.01, 0]}>
        <circleGeometry args={[1.15, 64]} />
        <meshStandardMaterial
          map={discTex}
          emissive="#22D3EE"
          emissiveIntensity={0.48}
          transparent
          opacity={0.82}
          roughness={0.18}
          metalness={0.25}
        />
      </mesh>

      {/* Crisp cyan upper rim halo */}
      <mesh rotation={[-Math.PI / 2, 0, 0]} position={[0, 0.02, 0]}>
        <torusGeometry args={[1.18, 0.028, 16, 96]} />
        <meshStandardMaterial
          color="#67E8F9"
          emissive="#22D3EE"
          emissiveIntensity={2.1}
          toneMapped={false}
        />
      </mesh>

      {/* Violet lower base bevel ring */}
      <mesh rotation={[-Math.PI / 2, 0, 0]} position={[0, -0.52, 0]}>
        <torusGeometry args={[1.34, 0.024, 16, 96]} />
        <meshStandardMaterial
          color="#C4B5FD"
          emissive="#8B5CF6"
          emissiveIntensity={1.9}
          toneMapped={false}
        />
      </mesh>

      {/* Delicate electric-lime accent ring echoing the Rentiq logo */}
      <mesh rotation={[-Math.PI / 2, 0, 0]} position={[0, -0.14, 0]}>
        <torusGeometry args={[1.25, 0.012, 12, 96, Math.PI * 1.15]} />
        <meshStandardMaterial
          color="#D9F99D"
          emissive="#C6F432"
          emissiveIntensity={2.0}
          toneMapped={false}
        />
      </mesh>

      {/* Wide orbital glass track matching the device carousel path */}
      <group ref={outerTrackRef} rotation={[-Math.PI / 2, 0, 0]} position={[0, 0.24, 0]} scale={[1, 0.56, 1]}>
        <mesh>
          <torusGeometry args={[2.12, 0.016, 12, 96]} />
          <meshStandardMaterial
            color="#93C5FD"
            emissive="#3B82F6"
            emissiveIntensity={1.35}
            transparent
            opacity={0.7}
            toneMapped={false}
          />
        </mesh>
        <mesh rotation={[0, 0, Math.PI * 0.4]}>
          <torusGeometry args={[2.32, 0.01, 10, 96, Math.PI * 0.72]} />
          <meshStandardMaterial
            color="#67E8F9"
            emissive="#22D3EE"
            emissiveIntensity={1.6}
            toneMapped={false}
          />
        </mesh>
      </group>

      {/* Counter-rotating mid halo ring */}
      <mesh ref={midRingRef} rotation={[-Math.PI / 2, 0, 0]} position={[0, 0.06, 0]}>
        <torusGeometry args={[1.56, 0.014, 12, 84, Math.PI * 1.45]} />
        <meshStandardMaterial
          color="#C4B5FD"
          emissive="#8B5CF6"
          emissiveIntensity={1.7}
          toneMapped={false}
        />
      </mesh>

      {/* Floating luminous core diamond above pedestal center */}
      <group ref={coreRingRef} position={[0, 0.56, 0]}>
        <mesh rotation={[0.45, 0.4, 0]}>
          <octahedronGeometry args={[0.16, 0]} />
          <meshPhysicalMaterial
            color="#C4B5FD"
            emissive="#22D3EE"
            emissiveIntensity={1.3}
            metalness={0.35}
            roughness={0.1}
            transparent
            opacity={0.85}
            toneMapped={false}
          />
        </mesh>
        <mesh rotation={[Math.PI / 2, 0, 0]}>
          <torusGeometry args={[0.32, 0.01, 10, 48]} />
          <meshStandardMaterial
            color="#D9F99D"
            emissive="#C6F432"
            emissiveIntensity={1.75}
            toneMapped={false}
          />
        </mesh>
      </group>
    </group>
  );
}
