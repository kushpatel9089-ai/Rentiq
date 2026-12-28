export default function HeadphonesModel({
  position = [-1.58, 0.06, 0.3],
  rotation = [0.08, 0.42, -0.05],
}) {
  return (
    <group position={position} rotation={rotation}>
      {/* Headband arch */}
      <mesh position={[0, 0.24, 0]}>
        <torusGeometry args={[0.48, 0.065, 16, 48, Math.PI]} />
        <meshStandardMaterial color="#1E293B" metalness={0.78} roughness={0.28} />
      </mesh>

      {/* Metallic slider stems */}
      <mesh position={[-0.47, 0.08, 0]} rotation={[0, 0, 0.1]}>
        <cylinderGeometry args={[0.025, 0.025, 0.32, 12]} />
        <meshStandardMaterial color="#94A3B8" metalness={0.92} roughness={0.2} />
      </mesh>
      <mesh position={[0.47, 0.08, 0]} rotation={[0, 0, -0.1]}>
        <cylinderGeometry args={[0.025, 0.025, 0.32, 12]} />
        <meshStandardMaterial color="#94A3B8" metalness={0.92} roughness={0.2} />
      </mesh>

      {/* Left earcup */}
      <group position={[-0.44, -0.14, 0]} rotation={[0, 0, Math.PI / 2 - 0.12]}>
        <mesh>
          <cylinderGeometry args={[0.29, 0.25, 0.22, 32]} />
          <meshStandardMaterial color="#0F172A" metalness={0.7} roughness={0.28} />
        </mesh>
        {/* Plush cushion */}
        <mesh position={[0, -0.12, 0]} rotation={[Math.PI / 2, 0, 0]}>
          <torusGeometry args={[0.19, 0.075, 14, 32]} />
          <meshStandardMaterial color="#171E31" metalness={0.18} roughness={0.72} />
        </mesh>
        {/* Glowing purple outer ring */}
        <mesh position={[0, 0.115, 0]} rotation={[Math.PI / 2, 0, 0]}>
          <torusGeometry args={[0.21, 0.016, 10, 36]} />
          <meshStandardMaterial
            color="#C4B5FD"
            emissive="#7C3AED"
            emissiveIntensity={2.0}
            toneMapped={false}
          />
        </mesh>
      </group>

      {/* Right earcup */}
      <group position={[0.44, -0.14, 0]} rotation={[0, 0, -Math.PI / 2 + 0.12]}>
        <mesh>
          <cylinderGeometry args={[0.29, 0.25, 0.22, 32]} />
          <meshStandardMaterial color="#0F172A" metalness={0.7} roughness={0.28} />
        </mesh>
        {/* Plush cushion */}
        <mesh position={[0, -0.12, 0]} rotation={[Math.PI / 2, 0, 0]}>
          <torusGeometry args={[0.19, 0.075, 14, 32]} />
          <meshStandardMaterial color="#171E31" metalness={0.18} roughness={0.72} />
        </mesh>
        {/* Glowing cyan outer ring */}
        <mesh position={[0, 0.115, 0]} rotation={[Math.PI / 2, 0, 0]}>
          <torusGeometry args={[0.21, 0.016, 10, 36]} />
          <meshStandardMaterial
            color="#67E8F9"
            emissive="#22D3EE"
            emissiveIntensity={2.0}
            toneMapped={false}
          />
        </mesh>
      </group>
    </group>
  );
}
