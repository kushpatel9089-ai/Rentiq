import { useEffect, useMemo, useRef } from 'react';
import { Canvas, useFrame } from '@react-three/fiber';
import { Environment, Lightformer } from '@react-three/drei';
import * as THREE from 'three';
import GlassPedestal3D from './devices/GlassPedestal3D.jsx';
import LaptopModel from './devices/LaptopModel.jsx';
import CameraModel from './devices/CameraModel.jsx';
import SmartphoneModel from './devices/SmartphoneModel.jsx';
import HeadphonesModel from './devices/HeadphonesModel.jsx';
import SmartwatchModel from './devices/SmartwatchModel.jsx';
import { createParticleSpriteTexture } from './devices/proceduralTextures.js';

const ORBIT_ITEMS = [
  {
    id: 'laptop',
    angle: 0.12,
    baseScale: 0.56,
    yOffset: 0.24,
    render: () => <LaptopModel position={[0, -0.18, 0]} rotation={[0.04, 0, 0]} />,
  },
  {
    id: 'camera',
    angle: (Math.PI * 2) / 5 + 0.12,
    baseScale: 0.86,
    yOffset: 0.34,
    render: () => <CameraModel position={[0, 0, 0]} rotation={[0.05, 0.2, 0]} />,
  },
  {
    id: 'headphones',
    angle: (Math.PI * 4) / 5 + 0.12,
    baseScale: 0.84,
    yOffset: 0.36,
    render: () => <HeadphonesModel position={[0, 0, 0]} rotation={[0.06, 0.15, 0]} />,
  },
  {
    id: 'smartwatch',
    angle: (Math.PI * 6) / 5 + 0.12,
    baseScale: 0.96,
    yOffset: 0.42,
    render: () => <SmartwatchModel position={[0, 0, 0]} rotation={[0.08, 0.1, -0.06]} />,
  },
  {
    id: 'phone',
    angle: (Math.PI * 8) / 5 + 0.12,
    baseScale: 0.78,
    yOffset: 0.38,
    render: () => <SmartphoneModel position={[0, 0, 0]} rotation={[-0.04, -0.12, 0.04]} />,
  },
];

function AuroraDust({ count = 90, reducedMotion }) {
  const ref = useRef();
  const spriteTex = useMemo(() => createParticleSpriteTexture(), []);

  const { positions, colors } = useMemo(() => {
    const pos = new Float32Array(count * 3);
    const col = new Float32Array(count * 3);
    const palette = [
      new THREE.Color('#8B5CF6'),
      new THREE.Color('#3B82F6'),
      new THREE.Color('#22D3EE'),
      new THREE.Color('#C6F432'),
    ];
    for (let i = 0; i < count; i++) {
      const r = 1.6 + Math.random() * 3.8;
      const a = Math.random() * Math.PI * 2;
      pos[i * 3] = Math.cos(a) * r;
      pos[i * 3 + 1] = (Math.random() - 0.5) * 3.6;
      pos[i * 3 + 2] = Math.sin(a) * r * 0.75 - 1.2;
      const c = palette[i === 0 ? 3 : i % (palette.length - 1)];
      col[i * 3] = c.r;
      col[i * 3 + 1] = c.g;
      col[i * 3 + 2] = c.b;
    }
    return { positions: pos, colors: col };
  }, [count]);

  useEffect(() => () => spriteTex.dispose(), [spriteTex]);

  useFrame((_, delta) => {
    if (!ref.current || reducedMotion) return;
    ref.current.rotation.y += delta * 0.04;
  });

  return (
    <points ref={ref}>
      <bufferGeometry>
        <bufferAttribute attach="attributes-position" count={count} array={positions} itemSize={3} />
        <bufferAttribute attach="attributes-color" count={count} array={colors} itemSize={3} />
      </bufferGeometry>
      <pointsMaterial
        size={0.1}
        map={spriteTex}
        vertexColors
        transparent
        opacity={0.78}
        depthWrite={false}
        blending={THREE.AdditiveBlending}
      />
    </points>
  );
}

function OrbitCarouselRig({ pointerRef, reducedMotion }) {
  const tiltRef = useRef();
  const itemRefs = useRef([]);
  const orbitRef = useRef(0);

  useFrame((state, delta) => {
    const t = state.clock.elapsedTime;
    if (!reducedMotion) {
      orbitRef.current += delta * 0.24;
    }

    // Smooth mouse-parallax tilt on the entire pedestal + carousel
    if (tiltRef.current) {
      const px = reducedMotion ? 0 : pointerRef?.current?.x || 0;
      const py = reducedMotion ? 0 : pointerRef?.current?.y || 0;
      const alpha = Math.min(1, delta * 5.0);
      tiltRef.current.rotation.y = THREE.MathUtils.lerp(tiltRef.current.rotation.y, px * 0.24, alpha);
      tiltRef.current.rotation.x = THREE.MathUtils.lerp(
        tiltRef.current.rotation.x,
        0.18 + py * 0.12,
        alpha
      );
    }

    // Position each rental device smoothly on the glowing 3D orbital ellipse
    const rx = 2.08;
    const rz = 1.24;
    ORBIT_ITEMS.forEach((item, idx) => {
      const g = itemRefs.current[idx];
      if (!g) return;
      const theta = item.angle + orbitRef.current;
      const x = Math.sin(theta) * rx;
      const z = Math.cos(theta) * rz;
      const bob = reducedMotion ? 0 : Math.sin(t * 1.45 + idx * 1.25) * 0.085;
      const depthNorm = (z + rz) / (rz * 2); // 0 in back -> 1 in front
      const scale = item.baseScale * (0.76 + depthNorm * 0.34);

      g.position.set(x, item.yOffset + bob + (1 - depthNorm) * 0.22, z);
      g.scale.setScalar(scale);
      // Gently face toward the viewer so product screens and lenses shine cleanly
      g.rotation.y = Math.sin(theta) * 0.22;
    });
  });

  return (
    <group ref={tiltRef} position={[0, -0.02, 0]} scale={0.95}>
      <GlassPedestal3D reducedMotion={reducedMotion} />

      <pointLight position={[-1.6, 0.2, 1.5]} color="#8B5CF6" intensity={6.5} distance={7} />
      <pointLight position={[1.8, 0.35, 1.4]} color="#22D3EE" intensity={5.8} distance={7} />
      <pointLight position={[0, -0.3, 0.8]} color="#C6F432" intensity={2.2} distance={4.5} />

      {ORBIT_ITEMS.map((item, idx) => (
        <group
          key={item.id}
          ref={(el) => {
            itemRefs.current[idx] = el;
          }}
        >
          {item.render()}
        </group>
      ))}
    </group>
  );
}

export default function CarouselScene3D({ pointerRef, reducedMotion, onContextLost }) {
  return (
    <Canvas
      dpr={[1, 1.75]}
      camera={{ position: [0, 0.45, 6.2], fov: 40, near: 0.1, far: 30 }}
      gl={{ antialias: true, alpha: true, powerPreference: 'high-performance' }}
      onCreated={({ gl }) => {
        const handleLost = (e) => {
          e.preventDefault();
          onContextLost?.();
        };
        gl.domElement.addEventListener('webglcontextlost', handleLost, false);
      }}
    >
      <ambientLight intensity={0.55} color="#CBD5E1" />
      <hemisphereLight args={['#DDD6FE', '#05060F', 0.7]} />
      <directionalLight position={[4, 6, 5]} intensity={1.35} color="#F8FAFC" />
      <directionalLight position={[-5, 3, 2]} intensity={0.9} color="#8B5CF6" />
      <directionalLight position={[3, -1, -3]} intensity={0.75} color="#22D3EE" />

      <Environment resolution={128} frames={1}>
        <Lightformer form="ring" intensity={1.7} color="#8B5CF6" position={[-4, 4, 3]} scale={6} />
        <Lightformer form="circle" intensity={1.8} color="#22D3EE" position={[4, 2, 4]} scale={4} />
        <Lightformer form="rect" intensity={0.9} color="#C6F432" position={[0, -2, 3]} scale={[5, 2, 1]} />
        <Lightformer
          form="rect"
          intensity={1.1}
          color="#FFFFFF"
          position={[0, 6, 2]}
          rotation={[Math.PI / 2, 0, 0]}
          scale={[8, 4, 1]}
        />
      </Environment>

      <AuroraDust count={reducedMotion ? 32 : 88} reducedMotion={reducedMotion} />
      <OrbitCarouselRig pointerRef={pointerRef} reducedMotion={reducedMotion} />
    </Canvas>
  );
}
