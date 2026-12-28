import { RoundedBox } from '@react-three/drei';

export default function CameraModel({
  position = [0.68, -0.34, 0.92],
  rotation = [0.06, -0.38, -0.03],
}) {
  return (
    <group position={position} rotation={rotation}>
      {/* Camera main body */}
      <RoundedBox args={[0.92, 0.56, 0.42]} radius={0.055} smoothness={4}>
        <meshStandardMaterial color="#111827" metalness={0.58} roughness={0.38} />
      </RoundedBox>

      {/* Right ergonomic grip */}
      <RoundedBox args={[0.24, 0.54, 0.48]} radius={0.07} smoothness={4} position={[-0.36, 0, 0.09]}>
        <meshStandardMaterial color="#0B0F1E" metalness={0.35} roughness={0.62} />
      </RoundedBox>

      {/* Top viewfinder hump */}
      <RoundedBox args={[0.36, 0.18, 0.34]} radius={0.04} smoothness={3} position={[0.02, 0.33, -0.01]}>
        <meshStandardMaterial color="#1F2937" metalness={0.68} roughness={0.3} />
      </RoundedBox>

      {/* Shutter dial */}
      <mesh position={[-0.28, 0.30, 0.04]}>
        <cylinderGeometry args={[0.068, 0.072, 0.06, 20]} />
        <meshStandardMaterial color="#94A3B8" metalness={0.9} roughness={0.22} />
      </mesh>

      {/* Lens mount collar */}
      <mesh rotation={[Math.PI / 2, 0, 0]} position={[0.05, -0.01, 0.24]}>
        <cylinderGeometry args={[0.26, 0.27, 0.08, 32]} />
        <meshStandardMaterial color="#475569" metalness={0.86} roughness={0.22} />
      </mesh>

      {/* Telephoto lens barrel */}
      <mesh rotation={[Math.PI / 2, 0, 0]} position={[0.05, -0.01, 0.44]}>
        <cylinderGeometry args={[0.235, 0.245, 0.38, 32]} />
        <meshStandardMaterial color="#0F172A" metalness={0.62} roughness={0.36} />
      </mesh>

      {/* Purple/cyan luminous lens accent ring */}
      <mesh position={[0.05, -0.01, 0.56]}>
        <torusGeometry args={[0.24, 0.014, 12, 48]} />
        <meshStandardMaterial
          color="#67E8F9"
          emissive="#22D3EE"
          emissiveIntensity={2.0}
          toneMapped={false}
        />
      </mesh>

      {/* Inner violet aperture ring */}
      <mesh position={[0.05, -0.01, 0.625]}>
        <torusGeometry args={[0.17, 0.01, 10, 40]} />
        <meshStandardMaterial
          color="#C4B5FD"
          emissive="#7C3AED"
          emissiveIntensity={1.6}
          toneMapped={false}
        />
      </mesh>

      {/* Multi-coated front glass element */}
      <mesh position={[0.05, -0.01, 0.62]}>
        <sphereGeometry args={[0.165, 28, 16, 0, Math.PI * 2, 0, Math.PI / 3.4]} />
        <meshStandardMaterial
          color="#1D4ED8"
          emissive="#0891B2"
          emissiveIntensity={0.65}
          metalness={0.95}
          roughness={0.05}
        />
      </mesh>
    </group>
  );
}
